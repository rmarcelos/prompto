require "test_helper"

# T36 (D2): a própria pessoa entra e sai de um time pela página dele. Entra sempre como membro: o cargo de moderador é
# dado por quem gerencia o time, na mesma página (TeamUsersController). O criador não sai, porque é sempre o moderador
# do time (T1B).
class TeamMembershipsControllerTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @creator = create_user("t36-criador-#{token}", "T36 Criador")
    @user = create_user("t36-pessoa-#{token}", "T36 Pessoa")
    @team = Team.create!(name: "Equipe T36 #{token}", creator: @creator, updater: @creator)
    @team.team_users.create!(user: @creator, is_group_mod: true)
  end

  test "T36: quem não participa entra no time como membro, mesmo que o pedido mande o cargo de moderador" do
    other = create_user("t36-outra-#{SecureRandom.hex(4)}", "T36 Outra")
    sign_in @user

    assert_difference("TeamUser.count", 1) do
      post team_membership_path(@team), params: { is_group_mod: "1", membership: { is_group_mod: "1" },
                                                  team_user: { is_group_mod: "1", user_id: other.id } }
    end

    assert_response :see_other
    assert_redirected_to team_path(@team)
    assert_equal I18n.t("teams.membership.flashes.create.success"), flash[:success]
    assert_equal false, membership(@user).is_group_mod
    # Entra só quem pediu, e o cargo forjado não dá o que daria: gerenciar o time.
    assert_nil @team.team_users.find_by(user: other)
    assert_not TeamPolicy.new(@user, @team).manage?
  end

  test "T36: entrar duas vezes não duplica o vínculo" do
    sign_in @user

    assert_difference("TeamUser.count", 1) do
      post team_membership_path(@team)
      post team_membership_path(@team)
    end

    assert_response :see_other
    assert_redirected_to team_path(@team)
    assert_equal I18n.t("teams.membership.flashes.create.already_member"), flash[:info]
    assert_equal false, membership(@user).is_group_mod
  end

  # Um "Entrar" forjado por quem já é moderador não o rebaixa a membro.
  test "T36: entrar de novo não muda o cargo de quem já participa" do
    @team.team_users.create!(user: @user, is_group_mod: true)
    sign_in @user

    assert_no_difference("TeamUser.count") { post team_membership_path(@team), params: { is_group_mod: "0" } }

    assert_redirected_to team_path(@team)
    assert_equal true, membership(@user).is_group_mod
  end

  test "T36: quem participa sai do time e volta para a página do time (303)" do
    @team.team_users.create!(user: @user, is_group_mod: false)
    sign_in @user

    assert_difference("TeamUser.count", -1) { delete team_membership_path(@team) }

    assert_response :see_other
    assert_redirected_to team_path(@team)
    assert_equal I18n.t("teams.membership.flashes.destroy.success"), flash[:info]
    assert_nil @team.team_users.find_by(user: @user)

    # Sair de novo (outra aba aberta): nada muda.
    assert_no_difference("TeamUser.count") { delete team_membership_path(@team) }
    assert_response :see_other
    assert_redirected_to team_path(@team)
    assert_equal I18n.t("teams.membership.flashes.destroy.not_member"), flash[:info]
  end

  # D2: sair é permitido também para o moderador do time; ele perde o cargo e, se voltar, volta como membro.
  test "T36: o moderador que não criou o time sai e, ao voltar, entra como membro" do
    @team.team_users.create!(user: @user, is_group_mod: true)
    sign_in @user

    assert_difference("TeamUser.count", -1) { delete team_membership_path(@team) }
    assert_response :see_other

    post team_membership_path(@team)
    assert_equal false, membership(@user).is_group_mod
  end

  test "T36: o criador não sai do time (aviso no HTML, 403 no JSON)" do
    sign_in @creator

    assert_no_difference("TeamUser.count") do
      delete team_membership_path(@team)
      assert_response :see_other
      assert_redirected_to team_path(@team)
      assert_equal I18n.t("teams.membership.flashes.destroy.creator_forbidden"), flash[:error]

      delete team_membership_path(@team), as: :json
      assert_response :forbidden
    end

    assert_equal true, membership(@creator).is_group_mod
  end

  test "T36: quem não está logado vai para o login" do
    assert_no_difference("TeamUser.count") do
      post team_membership_path(@team)
      assert_redirected_to new_user_session_path

      delete team_membership_path(@team)
      assert_redirected_to new_user_session_path
    end
  end

  # Quem sai deixa de ver os prompts compartilhados só com o time, mas os prompts que ele mesmo compartilhou continuam
  # lá: o time conta com eles, e o autor os tira pela página do prompt ("Remover visualização").
  test "T36: os prompts de quem sai continuam compartilhados com o time" do
    @team.team_users.create!(user: @user, is_group_mod: false)
    category = Category.create!(name: "Categoria T36 #{SecureRandom.hex(4)}", color: "#123456", creator: @user, updater: @user)
    prompt = Prompt.create!(title: "Prompt T36", description: "Descricao", content: "Conteudo", category: category,
                            visibility: "team", is_anonymous: false, creator: @user, updater: @user,
                            selected_team_ids_for_validation: [ @team.id ])
    prompt.prompt_teams.create!(team: @team, creator: @user)
    sign_in @user

    delete team_membership_path(@team)

    assert_equal [ @team.id ], prompt.reload.team_ids
    assert Prompt.visible_to(@creator).exists?(prompt.id), "o time continua vendo o prompt"
    assert Prompt.visible_to(@user).exists?(prompt.id), "o autor continua vendo o próprio prompt"
  end

  # Sem gestor sobrando: o criador é sempre moderador e não sai. O time só fica sem moderador quando o criador é o
  # system (a conta de quem criou foi excluída); o último moderador sai do mesmo jeito, e o admin continua gerenciando.
  test "T36: o último moderador que não é o criador também sai; o admin continua gerenciando o time" do
    system_user = User.system_user
    team = Team.create!(name: "Equipe T36 do system #{SecureRandom.hex(4)}", creator: system_user, updater: system_user)
    team.team_users.create!(user: @user, is_group_mod: true)
    admin = create_user("t36-admin-#{SecureRandom.hex(4)}", "T36 Admin", role: "admin")
    sign_in @user

    assert_difference("TeamUser.count", -1) { delete team_membership_path(team) }

    assert_response :see_other
    assert_not team.team_users.exists?(is_group_mod: true)
    assert TeamPolicy.new(admin, team).manage?
  end

  private

  def create_user(handle, name, role: "user")
    User.create!(email: "#{handle}@example.com", name: name, role: role, password: "123456", password_confirmation: "123456")
  end

  def membership(user)
    @team.team_users.find_by!(user: user)
  end
end
