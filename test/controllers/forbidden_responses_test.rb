require "test_helper"

# Resposta de cada controller para quem não pode (T11). As regras passaram para app/policies, e o destino
# e a mensagem continuam os mesmos de antes. Os casos que já tinham teste (cadastro de usuário, editar e
# excluir prompt, favoritar o próprio prompt) ficam nos testes de cada controller.
class ForbiddenResponsesTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @manager = create_user("gestor-#{token}", "Gestor")
    @member = create_user("membro-#{token}", "Membro")
    @outsider = create_user("comum-#{token}", "Comum")
    @team = Team.create!(name: "Equipe Proibida #{token}", creator: @manager, updater: @manager)
    @team.team_users.create!(user: @manager, is_group_mod: true)
    @team.team_users.create!(user: @member, is_group_mod: false)
  end

  test "membro que não gerencia a equipe não renomeia nem exclui" do
    sign_in @member

    patch team_path(@team), params: { team: { name: "Equipe Renomeada" } }

    assert_redirected_to team_path(@team)
    assert_equal I18n.t("teams.flashes.update.forbidden"), flash[:error]
    assert_not_equal "Equipe Renomeada", @team.reload.name

    assert_no_difference("Team.count") { delete team_path(@team) }
    assert_redirected_to team_path(@team)
    assert_equal I18n.t("teams.flashes.update.forbidden"), flash[:error]
  end

  test "membro que não gerencia a equipe não adiciona, promove nem remove membros" do
    sign_in @member

    assert_no_difference("TeamUser.count") do
      post team_team_users_path(@team), params: { team_user: { user_id: @outsider.id, is_group_mod: "1" } }
    end
    assert_redirected_to team_path(@team)
    assert_equal I18n.t("teams.flashes.update.forbidden"), flash[:error]

    patch team_team_user_path(@team, @member), params: { team_user: { user_id: @member.id, is_group_mod: "1" } }
    assert_redirected_to team_path(@team)
    assert_not @team.team_users.find_by!(user: @member).is_group_mod

    assert_no_difference("TeamUser.count") { delete team_team_user_path(@team, @manager) }
    assert_redirected_to team_path(@team)
    assert_equal I18n.t("teams.flashes.update.forbidden"), flash[:error]
  end

  test "quem não é autor do prompt nem gestor da equipe não tira o prompt da equipe" do
    author = create_user("autor-#{SecureRandom.hex(4)}", "Autor")
    category = Category.create!(name: "Categoria Proibida #{SecureRandom.hex(4)}", color: "#123456", creator: author, updater: author)
    prompt = Prompt.create!(title: "Prompt Público", description: "Descricao", content: "Conteudo", category: category,
                            visibility: "public", is_anonymous: false, creator: author, updater: author)
    prompt.prompt_teams.create!(team: @team, creator: author)

    sign_in @member

    assert_no_difference("PromptTeam.count") { delete prompt_prompt_team_path(prompt, @team) }
    assert_redirected_to prompt_path(prompt)
    assert_equal I18n.t("prompts.team_shares.flashes.destroy.forbidden"), flash[:error]
  end

  test "usuário comum não edita o perfil nem as equipes de outra pessoa" do
    sign_in @outsider

    get edit_user_path(@member)
    assert_redirected_to user_path(@member)
    assert_equal I18n.t("users.flashes.update.forbidden"), flash[:error]

    patch user_path(@member), params: { user: { name: "Nome Trocado" } }
    assert_redirected_to user_path(@member)
    assert_equal "Membro", @member.reload.name

    patch team_memberships_user_path(@member), params: { team_memberships: { @team.id.to_s => { selected: "0" } } }
    assert_redirected_to user_path(@member)
    assert_equal I18n.t("users.flashes.update.forbidden"), flash[:error]
    assert @team.team_users.exists?(user: @member)
  end

  test "só o dono do perfil troca o avatar, nem o admin troca o de outra pessoa" do
    admin = User.create!(email: "admin-avatar-#{SecureRandom.hex(4)}@example.com", name: "Admin Avatar", role: "admin",
                         password: "123456", password_confirmation: "123456")
    sign_in admin

    delete avatar_user_path(@member)
    assert_redirected_to user_path(@member)
    assert_equal I18n.t("users.flashes.update.forbidden"), flash[:error]

    patch avatar_user_path(@member), params: { user: { avatar_upload: "" } }
    assert_redirected_to user_path(@member)
    assert_equal I18n.t("users.flashes.update.forbidden"), flash[:error]
  end

  private

  def create_user(handle, name)
    User.create!(email: "#{handle}@example.com", name: name, role: "user", password: "123456", password_confirmation: "123456")
  end
end
