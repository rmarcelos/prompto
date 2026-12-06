require "test_helper"

class Users::DeletionTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @user = create_user("excluido")
    @other = create_user("outro")
  end

  test "prompts e comentários passam para o system, como criador e como editor" do
    own_prompt = create_prompt(@user)
    edited_prompt = create_prompt(@other)
    edited_prompt.update!(updater: @user)
    own_comment = create_comment(own_prompt, @user)
    edited_comment = create_comment(edited_prompt, @other)
    edited_comment.update!(updater: @user)

    Users::Deletion.new(user: @user).call

    system_id = User.system_user.id
    assert_not User.exists?(@user.id)
    assert_equal [ system_id, system_id ], [ own_prompt.reload.creator_id, own_prompt.updater_id ]
    assert_equal [ @other.id, system_id ], [ edited_prompt.reload.creator_id, edited_prompt.updater_id ]
    assert_equal [ system_id, system_id ], [ own_comment.reload.creator_id, own_comment.updater_id ]
    assert_equal [ @other.id, system_id ], [ edited_comment.reload.creator_id, edited_comment.updater_id ]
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

  test "dois usuários que comentaram o mesmo prompt podem ser excluídos" do
    prompt = create_prompt(create_user("autor"))
    first_comment = create_comment(prompt, @user)
    second_comment = create_comment(prompt, @other)

    Users::Deletion.new(user: @user).call
    Users::Deletion.new(user: @other).call

    system_id = User.system_user.id
    assert_equal [ system_id, system_id ], [ first_comment.reload.creator_id, second_comment.reload.creator_id ]
    assert second_comment.update(content: "Continua editável"), second_comment.errors.full_messages.to_sentence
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
    others_prompt = create_prompt(@other)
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

  # Cria uma linha da pessoa em cada tabela que aponta para users. Se uma migração nova criar outra
  # referência, o teste falha até o Users::Deletion tratar dela (e até o teste criar a linha).
  test "nenhuma chave estrangeira para users impede a exclusão" do
    prompt = create_prompt(@user)
    create_comment(prompt, @user)
    Tag.create!(name: "etiqueta-#{SecureRandom.hex(4)}", color: "#654321", creator: @user, updater: @user)
    team = create_team(@user)
    PromptTeam.create!(prompt: prompt, team: team, creator: @user)
    TeamUser.create!(team: team, user: @user)
    others_prompt = create_prompt(@other)
    Favorite.create!(prompt: others_prompt, user: @user)
    PromptUsage.create!(prompt: others_prompt, user: @user)
    CommentVote.create!(comment: create_comment(others_prompt, @other), user: @user, value: -1)

    references = foreign_keys_to_users
    assert_empty references.reject { |table, column| rows_pointing_to(@user, table, column).positive? },
                 "o teste não cria linha nestas referências a users"

    Users::Deletion.new(user: @user).call

    assert_not User.exists?(@user.id)
    assert_empty references.select { |table, column| rows_pointing_to(@user, table, column).positive? }
  end

  private

  def create_user(label, role: "user")
    User.create!(email: "deletion-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Deletion #{label}", role: role,
                 password: "123456", password_confirmation: "123456")
  end

  def create_category(creator)
    Category.create!(name: "Categoria exclusão #{SecureRandom.hex(4)}", color: "#123456", creator: creator, updater: creator)
  end

  def create_prompt(creator)
    Prompt.create!(title: "Prompt exclusão", description: "Descricao", content: "Conteudo", category: create_category(creator),
                   visibility: "public", is_anonymous: false, creator: creator, updater: creator)
  end

  def create_comment(prompt, creator)
    Comment.create!(prompt: prompt, content: "Comentário", creator: creator, updater: creator)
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
