require "test_helper"

# T28: os números do perfil (prompts, curtidas e usos) contam e somam cada prompt uma vez. Para quem
# não é dono nem admin, os prompts do perfil vêm de `Prompt.visible_to`, que tem `distinct`: somar
# direto nele virava SUM(DISTINCT ...), e dois prompts com 3 curtidas cada davam 3, não 6.
class UserProfileStatsTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @author = create_user("user", "autor-t28-#{token}", "Autor T28 #{token}")
    @visitor = create_user("user", "visitante-t28-#{token}", "Visitante T28 #{token}")
    @fans = Array.new(3) { |index| create_user("user", "fa-#{index}-t28-#{token}", "Fã #{index} T28 #{token}") }
    @category = Category.create!(name: "Categoria T28 #{token}", color: "#123456", creator: @author, updater: @author)
  end

  test "T28: visitante vê a soma das curtidas de dois prompts com 3 curtidas cada" do
    2.times { |index| create_prompt("Curtido #{index}", favorites: 3) }

    # Prompts, curtidas e usos.
    assert_equal %w[2 6 0], profile_stats_seen_by(@visitor)
  end

  test "T28: visitante vê a soma dos usos de dois prompts com 3 usos cada" do
    2.times { |index| create_prompt("Usado #{index}", uses: 3) }

    assert_equal %w[2 0 6], profile_stats_seen_by(@visitor)
  end

  test "T28: prompt de equipe em duas equipes do visitante entra uma vez nos números" do
    teams = Array.new(2) { |index| Team.create!(name: "Equipe T28 #{index} #{SecureRandom.hex(4)}", creator: @author, updater: @author) }
    teams.each { |team| team.team_users.create!(user: @visitor, is_group_mod: false) }
    create_prompt("De equipe", favorites: 3, uses: 2, visibility: "team", teams: teams)
    create_prompt("Público", favorites: 3, uses: 2)

    # O join com prompt_teams repete o prompt de equipe; tirar o `distinct` sem mais nada contaria 3 e somaria 9.
    assert_equal %w[2 6 4], profile_stats_seen_by(@visitor)
  end

  test "T28: dono e admin continuam vendo a soma de todos os prompts do autor" do
    2.times { |index| create_prompt("Público #{index}", favorites: 3, uses: 3) }
    create_prompt("Privado", favorites: 3, uses: 3, visibility: "private")
    admin = create_user("admin", "admin-t28-#{SecureRandom.hex(4)}", "Admin T28")

    { "dono" => @author, "admin" => admin }.each do |label, viewer|
      assert_equal %w[3 9 9], profile_stats_seen_by(viewer), label
    end
  end

  private

  def profile_stats_seen_by(viewer)
    sign_in viewer
    get user_path(@author)
    assert_response :success

    stats = css_select(".profile-stat strong").map { |node| node.text.strip }
    sign_out viewer
    stats
  end

  def create_user(role, handle, name)
    User.create!(email: "#{handle}@empresa.example", name: name, role: role, password: "123456", password_confirmation: "123456")
  end

  # Curtidas e usos pelos modelos de verdade, para o counter cache preencher favorites_count e uses_count.
  # Os usos vêm de pessoas diferentes: cada pessoa conta 1 uso por prompt por dia (T33).
  def create_prompt(title, favorites: 0, uses: 0, visibility: "public", teams: [])
    prompt = Prompt.create!(title: "#{title} T28", description: "Descricao", content: "Conteudo", category: @category,
                            visibility: visibility, is_anonymous: false, creator: @author, updater: @author,
                            selected_team_ids_for_validation: teams.map(&:id))
    teams.each { |team| prompt.prompt_teams.create!(team: team, creator: @author) }
    @fans.first(favorites).each { |fan| Favorite.create!(user: fan, prompt: prompt) }
    @fans.first(uses).each { |fan| PromptUsage.create!(user: fan, prompt: prompt) }
    prompt
  end
end
