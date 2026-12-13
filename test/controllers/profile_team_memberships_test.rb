require "test_helper"

# S3 (D2): pelo perfil, a pessoa só entra e sai das equipes como membro, e desde a T36 o admin também (no perfil de
# alguém). O cargo de moderador é dado na página da equipe (TeamUsersController), por quem a gerencia ou pelo admin.
class ProfileTeamMembershipsTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @user = create_user("comum-#{token}", "Comum", "user")
    @manager = create_user("gestor-#{token}", "Gestor", "user")
    @team = create_team("Equipe Alvo #{token}", @manager)
    @other_team = create_team("Equipe Vizinha #{token}", @manager)
  end

  test "S3: usuário não se promove a moderador pelo perfil" do
    sign_in @user

    patch team_memberships_user_path(@user), params: memberships(@team => { selected: "1", is_group_mod: "1" })

    assert_redirected_to edit_user_path(@user)
    assert_equal false, membership(@user, @team).is_group_mod

    # O que a escalada liberava: excluir a equipe.
    assert_no_difference("Team.count") { delete team_path(@team) }
    assert_redirected_to team_path(@team)
    assert_equal I18n.t("teams.flashes.update.forbidden"), flash[:error]
  end

  test "S3: usuário entra numa equipe como membro" do
    sign_in @user

    # O formulário de quem não é admin só manda o "participa", sem o campo de cargo.
    assert_difference("TeamUser.count", 1) do
      patch team_memberships_user_path(@user), params: memberships(@team => { selected: "1" }, @other_team => { selected: "0" })
    end

    assert_redirected_to edit_user_path(@user)
    assert_equal I18n.t("users.flashes.team_memberships.success"), flash[:success]
    assert_equal false, membership(@user, @team).is_group_mod
    assert_nil @other_team.team_users.find_by(user: @user)
  end

  test "S3: sair de uma equipe pelo perfil funciona, inclusive para quem é moderador" do
    @team.team_users.create!(user: @user, is_group_mod: false)
    @other_team.team_users.create!(user: @user, is_group_mod: true)
    sign_in @user

    assert_difference("TeamUser.count", -2) do
      patch team_memberships_user_path(@user), params: memberships(@team => { selected: "0" }, @other_team => { selected: "0" })
    end

    assert_redirected_to edit_user_path(@user)
    assert_nil @team.team_users.find_by(user: @user)
    assert_nil @other_team.team_users.find_by(user: @user)
  end

  test "S3: moderador existente não perde nem ganha cargo pelo perfil sem ser admin" do
    @team.team_users.create!(user: @user, is_group_mod: true)
    @other_team.team_users.create!(user: @user, is_group_mod: false)
    sign_in @user

    patch team_memberships_user_path(@user), params: memberships(
      @team => { selected: "1", is_group_mod: "0" },
      @other_team => { selected: "1", is_group_mod: "1" }
    )

    assert_redirected_to edit_user_path(@user)
    assert_equal true, membership(@user, @team).is_group_mod
    assert_equal false, membership(@user, @other_team).is_group_mod

    # O formulário sem o campo de cargo também não mexe no cargo de quem continua na equipe.
    patch team_memberships_user_path(@user), params: memberships(@team => { selected: "1" }, @other_team => { selected: "1" })

    assert_redirected_to edit_user_path(@user)
    assert_equal true, membership(@user, @team).is_group_mod
    assert_equal false, membership(@user, @other_team).is_group_mod
  end

  test "S3: o campo de cargo não aparece para o comum" do
    @team.team_users.create!(user: @user, is_group_mod: true)
    sign_in @user

    get edit_user_path(@user)

    assert_response :success
    assert_select "[data-profile-team-modal] input[type=checkbox][name='team_memberships[#{@team.id}][selected]']", 1
    assert_select "[data-profile-team-modal] [name$='[is_group_mod]']", 0
    assert_select "[data-profile-team-modal] th", text: I18n.t("teams.show.role_column"), count: 0
    assert_select "[data-profile-team-modal]", text: /#{Regexp.escape(I18n.t("users.edit.team_modal.member_subtitle"))}/
  end

  # T36 (D2): o modal é só "participa ou não". Sem a coluna de cargo, o checkbox não aponta mais para um select (o
  # data-target-select-id que sobrou da T14) e o script não procura select nenhum. O criador vê o time marcado e
  # travado; quem é moderador vê o cargo ao lado do nome (sair o faz perder).
  test "T14: o modal do perfil é só participar, sem select de cargo nem data-target-select-id" do
    @team.team_users.create!(user: @user, is_group_mod: true)
    own_team = create_team("Equipe Própria #{SecureRandom.hex(4)}", @user)
    sign_in @user

    get edit_user_path(@user)

    assert_response :success
    assert_select "[data-profile-team-modal] thead th", 2
    assert_select "[data-profile-team-modal] th", text: I18n.t("users.edit.team_modal.selected_column"), count: 1
    assert_select "[data-profile-team-modal] select", 0
    assert_select "[data-profile-team-modal] [data-target-select-id]", 0
    assert_not_includes response.body, "targetSelectId"
    assert_select "[data-profile-team-modal] tr", text: /#{Regexp.escape(@team.name)}.*#{Regexp.escape(I18n.t("teams.memberships.roles.moderator"))}/m
    assert_select "[data-profile-team-modal] input[type=checkbox][name='team_memberships[#{own_team.id}][selected]'][checked][disabled]", 1
  end

  # T36 (D2): pelo perfil de outra pessoa, o admin também só marca de quais times ela participa. Quem entra fica como
  # membro (false, nunca nulo: T1B) e o cargo de quem já participa não muda, com ou sem o campo forjado. O cargo é dado
  # na página do time, que o admin gerencia.
  test "T36: pelo perfil, o admin também só marca participar; o cargo não muda" do
    admin = create_user("admin-#{SecureRandom.hex(4)}", "Admin", "admin")
    @team.team_users.create!(user: @user, is_group_mod: true)
    sign_in admin

    get edit_user_path(@user)

    assert_response :success
    assert_select "[data-profile-team-modal] thead th", 2
    assert_select "[data-profile-team-modal] [name$='[is_group_mod]']", 0
    assert_select "[data-profile-team-modal] input[type=checkbox][name='team_memberships[#{@other_team.id}][selected]']", 1

    patch team_memberships_user_path(@user), params: memberships(
      @team => { selected: "1", is_group_mod: "0" },
      @other_team => { selected: "1", is_group_mod: "1" }
    )

    assert_redirected_to edit_user_path(@user)
    assert_equal true, membership(@user, @team).is_group_mod
    assert_equal false, membership(@user, @other_team).is_group_mod

    patch team_memberships_user_path(@user), params: memberships(@team => { selected: "1" }, @other_team => { selected: "1" })

    assert_redirected_to edit_user_path(@user)
    assert_equal true, membership(@user, @team).is_group_mod
    assert_equal false, membership(@user, @other_team).is_group_mod
  end

  private

  def create_user(handle, name, role)
    User.create!(email: "#{handle}@example.com", name: name, role: role, password: "123456", password_confirmation: "123456")
  end

  # Como no TeamsController#create: quem cria a equipe entra nela como moderador.
  def create_team(name, creator)
    Team.create!(name: name, creator: creator, updater: creator).tap do |team|
      team.team_users.create!(user: creator, is_group_mod: true)
    end
  end

  def memberships(by_team)
    { team_memberships: by_team.to_h { |team, attributes| [ team.id.to_s, attributes ] } }
  end

  def membership(user, team)
    team.team_users.find_by!(user: user)
  end
end
