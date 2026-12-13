require "test_helper"

class Users::DeletionTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @user = create_user("excluido")
    @other = create_user("outro")
  end

  # T1C (decisão do dono, 06/12/2026): "Comentários e prompts privados são excluídos. Somente prompts
  # públicos e em equipe vão para system."
  test "T1C: excluir conta apaga os prompts privados dela" do
    private_prompt = create_prompt(@user, visibility: "private")
    others_comment = create_comment(private_prompt, @other)
    private_prompt.update!(pinned_comment: others_comment)
    CommentVote.create!(comment: others_comment, user: create_user("eleitor"), value: 1)
    Favorite.create!(prompt: private_prompt, user: @other)
    PromptUsage.create!(prompt: private_prompt, user: @other)
    tag = create_tag(@other)
    PromptTag.create!(prompt: private_prompt, tag: tag)
    team = create_team(@other)
    PromptTeam.create!(prompt: private_prompt, team: team, creator: @other)

    Users::Deletion.new(user: @user).call

    assert_not Prompt.exists?(private_prompt.id)
    [ Comment.where(prompt_id: private_prompt.id), CommentVote.where(comment_id: others_comment.id),
      Favorite.where(prompt_id: private_prompt.id), PromptUsage.where(prompt_id: private_prompt.id),
      PromptTag.where(prompt_id: private_prompt.id), PromptTeam.where(prompt_id: private_prompt.id) ].each do |rows|
      assert_not rows.exists?, rows.to_sql
    end
    # Só o prompt sai: quem comentou, a etiqueta e a equipe continuam.
    assert User.exists?(@other.id)
    assert Tag.exists?(tag.id)
    assert Team.exists?(team.id)
  end

  test "T1C: excluir conta apaga os comentários dela" do
    others_prompt = create_prompt(@other)
    own_prompt = create_prompt(@user)
    comment_on_others = create_comment(others_prompt, @user)
    comment_on_own = create_comment(own_prompt, @user)
    CommentVote.create!(comment: comment_on_others, user: @other, value: 1)
    CommentVote.create!(comment: comment_on_own, user: @other, value: -1)
    kept_comment = create_comment(others_prompt, @other)

    Users::Deletion.new(user: @user).call

    deleted_ids = [ comment_on_others.id, comment_on_own.id ]
    assert_not Comment.exists?(id: deleted_ids)
    assert_not CommentVote.exists?(comment_id: deleted_ids)
    assert_not Comment.exists?(creator_id: User.system_user.id), "nenhum comentário vai para o system"
    assert Comment.exists?(kept_comment.id)
    assert Prompt.exists?(own_prompt.id)
  end

  # T34: a exclusão de um comentário pela página é lógica, mas a de conta continua apagando os comentários de fato
  # (decisão do dono na T1C), inclusive os que a pessoa já tinha removido.
  test "T1C: excluir conta apaga também os comentários removidos (a exclusão lógica não vale para conta)" do
    prompt = create_prompt(@other)
    removed = create_comment(prompt, @user)
    CommentVote.create!(comment: removed, user: @other, value: 1)
    removed.remove!(by: @user)
    active = create_comment(prompt, @user)

    Users::Deletion.new(user: @user).call

    assert_not Comment.exists?(id: [ removed.id, active.id ])
    assert_not CommentVote.exists?(comment_id: removed.id)
  end

  test "T1C: comentário fixado apagado limpa pinned_comment_id" do
    prompt = create_prompt(@other)
    pinned = create_comment(prompt, @user)
    prompt.update!(pinned_comment: pinned)

    Users::Deletion.new(user: @user).call

    assert_not Comment.exists?(pinned.id)
    assert_nil prompt.reload.pinned_comment_id
  end

  test "T1C: prompts públicos e de equipe vão para system" do
    team = create_team(@other)
    public_prompt = create_prompt(@user)
    team_prompt = create_prompt(@user, visibility: "team", teams: [ team ])
    private_prompt = create_prompt(@user, visibility: "private")
    others_comment = create_comment(team_prompt, @other)
    Favorite.create!(prompt: team_prompt, user: @other)

    Users::Deletion.new(user: @user).call

    system_id = User.system_user.id
    assert_equal [ public_prompt.id, team_prompt.id ].sort, Prompt.where(creator_id: system_id).ids.sort
    assert_equal [ system_id, system_id ], [ public_prompt.reload.updater_id, team_prompt.reload.updater_id ]
    assert_not Prompt.exists?(private_prompt.id)
    # O prompt de equipe continua com a equipe, o compartilhamento e o que outras pessoas deixaram nele.
    assert_equal [ team.id ], team_prompt.team_ids
    assert_equal [ system_id ], team_prompt.prompt_teams.pluck(:creator_id)
    assert Comment.exists?(others_comment.id)
    assert_equal 1, team_prompt.favorites_count
  end

  # "Somente prompts públicos e em equipe vão para system": legado sem visibilidade válida não vai.
  test "T1C: prompt da conta excluída com visibilidade nula ou desconhecida é apagado" do
    prompts = [ nil, "desconhecida" ].map do |visibility|
      create_prompt(@user).tap { |prompt| prompt.update_column(:visibility, visibility) }
    end

    Users::Deletion.new(user: @user).call

    assert_not Prompt.exists?(id: prompts.map(&:id))
  end

  test "prompts e comentários de outras pessoas que ela só editou ficam, com o system como editor" do
    edited_prompt = create_prompt(@other)
    edited_private_prompt = create_prompt(@other, visibility: "private")
    edited_comment = create_comment(edited_prompt, @other)
    [ edited_prompt, edited_private_prompt, edited_comment ].each { |record| record.update!(updater: @user) }

    Users::Deletion.new(user: @user).call

    system_id = User.system_user.id
    assert_not User.exists?(@user.id)
    [ edited_prompt, edited_private_prompt, edited_comment ].each do |record|
      assert_equal [ @other.id, system_id ], [ record.reload.creator_id, record.updater_id ], record.class.name
    end
  end

  test "equipes, categorias, etiquetas e compartilhamentos com equipe ficam, com o system como autor" do
    team = create_team(@user)
    category = create_category(@user)
    tag = Tag.create!(name: "etiqueta-#{SecureRandom.hex(4)}", color: "#654321", creator: @user, updater: @user)
    prompt_team = PromptTeam.create!(prompt: create_prompt(@other), team: create_team(@other), creator: @user)

    Users::Deletion.new(user: @user).call

    system_id = User.system_user.id
    assert_equal [ system_id, system_id ], [ team.reload.creator_id, team.updater_id ]
    assert_equal [ system_id, system_id ], [ category.reload.creator_id, category.updater_id ]
    assert_equal [ system_id, system_id ], [ tag.reload.creator_id, tag.updater_id ]
    assert_equal system_id, prompt_team.reload.creator_id
  end

  test "favoritos, votos, usos e participações em equipe são apagados, e os contadores acompanham" do
    prompt = create_prompt(@other)
    comment = create_comment(prompt, @other)
    team = create_team(@other)
    Favorite.create!(prompt: prompt, user: @user)
    PromptUsage.create!(prompt: prompt, user: @user)
    CommentVote.create!(comment: comment, user: @user, value: 1)
    TeamUser.create!(team: team, user: @user, is_group_mod: true)
    assert_equal [ 1, 1, 1 ], [ prompt.reload.favorites_count, prompt.uses_count, comment.reload.votes_score ]

    Users::Deletion.new(user: @user).call

    assert_not Favorite.exists?(user_id: @user.id)
    assert_not PromptUsage.exists?(user_id: @user.id)
    assert_not CommentVote.exists?(user_id: @user.id)
    assert_not TeamUser.exists?(user_id: @user.id)
    assert_equal [ 0, 0, 0 ], [ prompt.reload.favorites_count, prompt.uses_count, comment.reload.votes_score ]
    assert Team.exists?(team.id)
  end

  test "o avatar é apagado" do
    @user.avatar.attach(io: StringIO.new("\x89PNG\r\n\x1A\navatar".b), filename: "avatar.png", content_type: "image/png")
    blob = @user.avatar.blob

    perform_enqueued_jobs(only: ActiveStorage::PurgeJob) { Users::Deletion.new(user: @user).call }

    assert_not ActiveStorage::Attachment.exists?(record_type: "User", record_id: @user.id)
    assert_not ActiveStorage::Blob.exists?(blob.id)
  end

  # Na T12 os comentários iam para o system, e a segunda exclusão violava o índice único de
  # comments (prompt_id, creator_id). Desde a T1C eles são apagados, e o índice voltou a ser único.
  test "dois usuários que comentaram o mesmo prompt podem ser excluídos" do
    prompt = create_prompt(create_user("autor"))
    first_comment = create_comment(prompt, @user)
    second_comment = create_comment(prompt, @other)

    Users::Deletion.new(user: @user).call
    Users::Deletion.new(user: @other).call

    assert_not Comment.exists?(id: [ first_comment.id, second_comment.id ])
    assert Prompt.exists?(prompt.id)
  end

  test "T1C: um comentário por pessoa em cada prompt vale também para o system e no banco" do
    prompt = create_prompt(@other)
    system_user = User.system_user
    create_comment(prompt, system_user)
    create_comment(prompt, @user)

    assert_not Comment.new(prompt: prompt, content: "De novo", creator: system_user, updater: system_user).valid?
    assert_raises(ActiveRecord::RecordNotUnique) do
      Comment.new(prompt: prompt, content: "De novo", creator: @user, updater: @user).save!(validate: false)
    end
  end

  test "o system é criado se ainda não existir e reaproveitado depois" do
    assert_not User.exists?(email: User::SYSTEM_EMAIL)

    Users::Deletion.new(user: @user).call
    system_user = User.find_by!(email: User::SYSTEM_EMAIL)

    assert_equal "user", system_user.role
    assert_no_difference("User.where(email: User::SYSTEM_EMAIL).count") { Users::Deletion.new(user: @other).call }
  end

  test "é uma transação: se a exclusão falhar, nada muda" do
    prompt = create_prompt(@user)
    private_prompt = create_prompt(@user, visibility: "private")
    others_prompt = create_prompt(@other)
    comment = create_comment(others_prompt, @user)
    others_prompt.update!(pinned_comment: comment)
    Favorite.create!(prompt: others_prompt, user: @user)
    PromptUsage.create!(prompt: others_prompt, user: @user)
    # Falha depois de o destroy! apagar o usuário, os favoritos e o resto.
    @user.define_singleton_method(:destroy!) do
      super()
      raise ActiveRecord::RecordNotDestroyed, "falha simulada"
    end

    assert_raises(ActiveRecord::RecordNotDestroyed) { Users::Deletion.new(user: @user).call }

    assert User.exists?(@user.id)
    assert_equal @user.id, prompt.reload.creator_id
    assert Prompt.exists?(private_prompt.id)
    assert Comment.exists?(comment.id)
    assert_equal comment.id, others_prompt.reload.pinned_comment_id
    assert Favorite.exists?(user_id: @user.id)
    assert PromptUsage.exists?(user_id: @user.id)
    assert_equal [ 1, 1 ], [ others_prompt.reload.favorites_count, others_prompt.uses_count ]
  end

  test "recusa excluir o usuário system, mesmo chamado direto" do
    system_user = User.system_user

    error = assert_raises(Users::Deletion::NotAllowed) { Users::Deletion.new(user: system_user).call }

    assert_equal "o usuário system não pode ser excluído", error.message
    assert User.exists?(system_user.id)
  end

  test "recusa excluir o último admin, mesmo chamado direto" do
    first_admin = create_user("primeiro-admin", role: "admin")
    second_admin = create_user("segundo-admin", role: "admin")
    Users::Deletion.new(user: second_admin).call

    error = assert_raises(Users::Deletion::NotAllowed) { Users::Deletion.new(user: first_admin).call }

    assert_equal "o último admin não pode ser excluído", error.message
    assert User.exists?(first_admin.id)
  end

  # A trava faz duas exclusões simultâneas de admin virarem a sequência do teste acima: a segunda
  # espera a primeira e encontra um admin só.
  test "trava as linhas de admin, antes da linha do usuário, ao excluir um admin" do
    create_user("outro-admin", role: "admin")
    admin = create_user("admin", role: "admin")
    locks = []
    count_locks = ->(*, payload) { locks << payload[:sql] if payload[:sql].include?("FOR UPDATE") }

    ActiveSupport::Notifications.subscribed(count_locks, "sql.active_record") { Users::Deletion.new(user: admin).call }

    assert_equal 2, locks.size, locks.join("\n")
    assert_match(/"users"\."role" = .* ORDER BY "users"\."id" ASC .*FOR UPDATE/, locks.first)
    assert_match(/"users"\."id" = .*FOR UPDATE/, locks.second)
  end

  # O que acontece, na exclusão, com cada coluna que aponta para users (T1C): passa para o system ou some
  # com a linha. prompts.creator_id vai para o system só nos públicos e de equipe: os privados são
  # apagados (testes T1C acima). comments.updater_id é o comentário de outra pessoa que ela editou.
  USER_REFERENCES = {
    %w[categories creator_id] => :system,
    %w[categories updater_id] => :system,
    %w[comment_votes user_id] => :deleted,
    %w[comments creator_id] => :deleted,
    %w[comments updater_id] => :system,
    %w[favorites user_id] => :deleted,
    %w[prompt_teams creator_id] => :system,
    %w[prompt_usages user_id] => :deleted,
    %w[prompts creator_id] => :system,
    %w[prompts updater_id] => :system,
    %w[tags creator_id] => :system,
    %w[tags updater_id] => :system,
    %w[team_users user_id] => :deleted,
    %w[teams creator_id] => :system,
    %w[teams updater_id] => :system
  }.freeze

  # Cria uma linha da pessoa em cada tabela que aponta para users. Se uma migração nova criar outra
  # referência, o teste falha até alguém decidir o destino dela (aqui e no Users::Deletion) e o teste
  # criar a linha.
  test "nenhuma chave estrangeira para users impede a exclusão, e cada uma tem o destino da regra" do
    assert_equal USER_REFERENCES.keys.sort, foreign_keys_to_users.sort, "referência a users sem destino em USER_REFERENCES"

    prompt = create_prompt(@user)
    private_prompt = create_prompt(@user, visibility: "private")
    create_comment(prompt, @user)
    create_tag(@user)
    team = create_team(@user)
    PromptTeam.create!(prompt: prompt, team: team, creator: @user)
    TeamUser.create!(team: team, user: @user)
    others_prompt = create_prompt(@other)
    Favorite.create!(prompt: others_prompt, user: @user)
    PromptUsage.create!(prompt: others_prompt, user: @user)
    others_comment = create_comment(others_prompt, @other)
    others_comment.update!(updater: @user)
    CommentVote.create!(comment: others_comment, user: @user, value: -1)

    assert_empty USER_REFERENCES.keys.reject { |table, column| rows_pointing_to(@user, table, column).positive? },
                 "o teste não cria linha nestas referências a users"

    Users::Deletion.new(user: @user).call

    assert_not User.exists?(@user.id)
    assert_not Prompt.exists?(private_prompt.id)
    system_user = User.system_user
    USER_REFERENCES.each do |(table, column), destination|
      assert_equal 0, rows_pointing_to(@user, table, column), "#{table}.#{column} ainda aponta para a conta excluída"
      assert_equal destination == :system, rows_pointing_to(system_user, table, column).positive?,
                   "#{table}.#{column} deveria ir para: #{destination}"
    end
  end

  private

  def create_user(label, role: "user")
    User.create!(email: "deletion-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Deletion #{label}", role: role,
                 password: "123456", password_confirmation: "123456")
  end

  def create_category(creator)
    Category.create!(name: "Categoria exclusão #{SecureRandom.hex(4)}", color: "#123456", creator: creator, updater: creator)
  end

  def create_prompt(creator, visibility: "public", teams: [])
    Prompt.create!(title: "Prompt exclusão", description: "Descricao", content: "Conteudo", category: create_category(creator),
                   visibility: visibility, is_anonymous: false, creator: creator, updater: creator,
                   selected_team_ids_for_validation: teams.map(&:id).presence).tap do |prompt|
      teams.each { |team| prompt.prompt_teams.create!(team: team, creator: creator) }
    end
  end

  def create_comment(prompt, creator)
    Comment.create!(prompt: prompt, content: "Comentário", creator: creator, updater: creator)
  end

  def create_tag(creator)
    Tag.create!(name: "etiqueta-#{SecureRandom.hex(4)}", color: "#654321", creator: creator, updater: creator)
  end

  def create_team(creator)
    Team.create!(name: "Equipe exclusão #{SecureRandom.hex(4)}", creator: creator, updater: creator)
  end

  def foreign_keys_to_users
    connection = ActiveRecord::Base.connection
    connection.tables.flat_map do |table|
      connection.foreign_keys(table).select { |key| key.to_table == "users" }.map { |key| [ table, key.column ] }
    end
  end

  def rows_pointing_to(user, table, column)
    connection = ActiveRecord::Base.connection
    connection.select_value(<<~SQL.squish).to_i
      SELECT COUNT(*) FROM #{connection.quote_table_name(table)} WHERE #{connection.quote_column_name(column)} = #{connection.quote(user.id)}
    SQL
  end
end
