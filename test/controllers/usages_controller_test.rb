require "test_helper"

# T33 (B7): o JS de copiar (card, leitor e editor) chama POST /prompts/:prompt_id/usage depois de copiar. O servidor
# grava no máximo 1 uso por pessoa por prompt por dia: 201 quando grava, 200 quando já havia o uso do dia. Sem login,
# 401; prompt que a pessoa não vê, 404 (o mesmo escopo Prompt.visible_to das outras ações); o autor, 403: o uso do
# próprio prompt não conta no "usos" do perfil nem no ranking "mais usados".
class UsagesControllerTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze
  JSON_HEADERS = { "Accept" => "application/json" }.freeze

  setup do
    @token = SecureRandom.hex(4)
    @author = create_user("user", "autor")
    @reader = create_user("user", "leitor")
    @category = Category.create!(name: "Categoria uso #{@token}", creator: @author, updater: @author)
    @prompt = create_prompt(@author)
  end

  test "B7: dois POSTs no mesmo dia gravam 1 uso (201 e depois 200), e o uses_count sobe 1" do
    sign_in @reader

    assert_difference -> { PromptUsage.count } => 1, -> { @prompt.reload.uses_count } => 1 do
      post prompt_usage_path(@prompt), headers: JSON_HEADERS
      assert_response :created
      assert_equal({ "uses_count" => 1 }, response.parsed_body)

      post prompt_usage_path(@prompt), headers: JSON_HEADERS
      assert_response :ok
      assert_equal({ "uses_count" => 1 }, response.parsed_body)
    end

    assert_equal [ [ @reader.id, Date.current ] ], PromptUsage.where(prompt: @prompt).pluck(:user_id, :used_on)
  end

  test "B7: no dia seguinte, o POST grava outro uso (201)" do
    sign_in @reader
    post prompt_usage_path(@prompt), headers: JSON_HEADERS
    assert_response :created

    post_usage_next_day(@reader, @prompt)

    assert_response :created
    assert_equal({ "uses_count" => 2 }, response.parsed_body)

    assert_equal 2, PromptUsage.where(prompt: @prompt, user: @reader).count
    assert_equal 2, @prompt.reload.uses_count
  end

  test "B7: quem não vê o prompt não registra uso (404), e nenhum aviso fica para a próxima página" do
    private_prompt = create_prompt(@author, visibility: "private")
    sign_in @reader

    assert_no_difference -> { PromptUsage.count } do
      post prompt_usage_path(private_prompt), headers: JSON_HEADERS
    end

    assert_response :not_found
    assert_empty flash
    assert_equal 0, private_prompt.reload.uses_count
  end

  test "B7: sem login, 401 e nada gravado" do
    assert_no_difference -> { PromptUsage.count } do
      post prompt_usage_path(@prompt), headers: JSON_HEADERS
    end

    assert_response :unauthorized
  end

  test "B7: o autor copiando o próprio prompt não conta (403) e nada é gravado" do
    sign_in @author

    assert_no_difference -> { PromptUsage.count } do
      post prompt_usage_path(@prompt), headers: JSON_HEADERS
    end

    assert_response :forbidden
    assert_equal 0, @prompt.reload.uses_count
  end

  test "B7: membro da equipe e admin registram uso nos prompts que veem" do
    team = Team.create!(name: "Equipe uso #{@token}", creator: @author, updater: @author)
    team.team_users.create!(user: @reader, is_group_mod: false)
    team_prompt = create_prompt(@author, visibility: "team", teams: [ team ])
    private_prompt = create_prompt(@author, visibility: "private")
    admin = create_user("admin", "admin")

    sign_in @reader
    post prompt_usage_path(team_prompt), headers: JSON_HEADERS
    assert_response :created
    sign_out @reader

    sign_in admin
    post prompt_usage_path(private_prompt), headers: JSON_HEADERS
    assert_response :created

    assert_equal [ 1, 1 ], [ team_prompt.reload.uses_count, private_prompt.reload.uses_count ]
  end

  test "B7: o ranking \"mais usados\" passa a listar o autor do prompt usado" do
    sign_in @reader
    get prompts_path(ranking_metric: "most_used", ranking_period: "weekly")
    assert_select ".prompts-ranking-user-link", count: 0

    post prompt_usage_path(@prompt), headers: JSON_HEADERS
    get prompts_path(ranking_metric: "most_used", ranking_period: "weekly")

    assert_select ".prompts-ranking-row", count: 1 do
      assert_select ".prompts-ranking-user-link", text: @author.name
      assert_select ".prompts-ranking-score-value", text: "1"
    end
  end

  test "B7: o número de usos do perfil do autor sobe 1 por pessoa no dia" do
    sign_in @reader
    2.times { post prompt_usage_path(@prompt), headers: JSON_HEADERS }

    get user_path(@author)

    # Prompts, curtidas e usos.
    assert_equal %w[1 0 1], css_select(".profile-stat strong").map { |node| node.text.strip }
  end

  test "B7: excluir pelo app um prompt com usos apaga o prompt e os usos" do
    other_reader = create_user("user", "outro-leitor")
    [ @reader, other_reader ].each { |reader| PromptUsage.create!(prompt: @prompt, user: reader) }
    sign_in @author

    delete prompt_path(@prompt)

    assert_redirected_to prompts_path
    assert_equal I18n.t("prompts.flashes.destroy.success"), flash[:success]
    assert_not Prompt.exists?(@prompt.id)
    assert_not PromptUsage.exists?(prompt_id: @prompt.id)
  end

  test "B7: excluir pelo app a conta de quem usou prompts apaga os usos e desconta o uses_count" do
    admin = create_user("admin", "admin")
    sign_in @reader
    post prompt_usage_path(@prompt), headers: JSON_HEADERS
    post_usage_next_day(@reader, @prompt)
    sign_out @reader
    assert_equal 2, @prompt.reload.uses_count

    sign_in admin
    delete user_path(@reader), params: { password: PASSWORD }

    assert_redirected_to users_path
    assert_not User.exists?(@reader.id)
    assert_not PromptUsage.exists?(user_id: @reader.id)
    assert_equal 0, @prompt.reload.uses_count
  end

  test "B7: excluir pelo app a conta de um autor apaga o prompt privado dele com os usos de outras pessoas" do
    admin = create_user("admin", "admin")
    private_prompt = create_prompt(@author, visibility: "private")
    sign_in admin
    post prompt_usage_path(private_prompt), headers: JSON_HEADERS
    post prompt_usage_path(@prompt), headers: JSON_HEADERS
    assert_equal 2, PromptUsage.where(user: admin).count

    delete user_path(@author), params: { password: PASSWORD }

    assert_redirected_to users_path
    assert_not Prompt.exists?(private_prompt.id)
    assert_not PromptUsage.exists?(prompt_id: private_prompt.id)
    # O público fica, com o system como autor, e o uso dele continua contando.
    assert_equal [ User.system_user.id, 1 ], [ @prompt.reload.creator_id, @prompt.uses_count ]
  end

  private

  # Um dia depois, a sessão já expirou (o Devise encerra depois de 30 minutos sem uso): a pessoa entra de novo.
  def post_usage_next_day(user, prompt)
    travel 1.day do
      sign_out user
      sign_in user
      post prompt_usage_path(prompt), headers: JSON_HEADERS
    end
  end

  def create_user(role, label)
    User.create!(email: "usages-#{label}-#{@token}@example.com", name: "Uso #{label} #{@token}", role: role,
                 password: PASSWORD, password_confirmation: PASSWORD)
  end

  def create_prompt(creator, visibility: "public", teams: [])
    Prompt.create!(title: "Prompt uso #{@token}", description: "Descricao", content: "Conteudo", category: @category,
                   visibility: visibility, is_anonymous: false, creator: creator, updater: creator,
                   selected_team_ids_for_validation: teams.map(&:id)).tap do |prompt|
      teams.each { |team| prompt.prompt_teams.create!(team: team, creator: creator) }
    end
  end
end
