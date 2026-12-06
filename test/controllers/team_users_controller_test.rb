require "test_helper"

class TeamUsersControllerTest < ActionDispatch::IntegrationTest
  test "manager can add a user to the team" do
    manager = User.create!(email: "team-user-manager@example.com", name: "Team User Manager", role: "user", password: "123456", password_confirmation: "123456")
    member = User.create!(email: "team-user-member@example.com", name: "Team User Member", role: "user", password: "123456", password_confirmation: "123456")
    team = Team.create!(name: "Equipe Membros", creator: manager, updater: manager)
    team.team_users.create!(user: manager, is_group_mod: true)

    sign_in manager

    assert_difference("TeamUser.count", 1) do
      post team_team_users_path(team), params: { team_user: { user_id: member.id, is_group_mod: "1" } }
    end

    assert_redirected_to team_path(team)
    assert team.team_users.exists?(user: member, is_group_mod: true)
  end

  test "manager can update a member role" do
    manager = User.create!(email: "team-user-role-manager@example.com", name: "Role Manager", role: "user", password: "123456", password_confirmation: "123456")
    member = User.create!(email: "team-user-role-member@example.com", name: "Role Member", role: "user", password: "123456", password_confirmation: "123456")
    team = Team.create!(name: "Equipe Papel", creator: manager, updater: manager)
    team.team_users.create!(user: manager, is_group_mod: true)
    team.team_users.create!(user: member, is_group_mod: false)

    sign_in manager

    patch team_team_user_path(team, member), params: { team_user: { user_id: member.id, is_group_mod: "1" } }

    assert_redirected_to team_path(team)
    assert team.team_users.find_by!(user: member).is_group_mod
  end

  test "creator cannot be removed from the team" do
    manager = User.create!(email: "team-user-destroy-manager@example.com", name: "Destroy Manager", role: "user", password: "123456", password_confirmation: "123456")
    team = Team.create!(name: "Equipe Bloqueada", creator: manager, updater: manager)
    team.team_users.create!(user: manager, is_group_mod: true)

    sign_in manager

    assert_no_difference("TeamUser.count") do
      delete team_team_user_path(team, manager)
    end

    assert_redirected_to team_path(team)
    assert_equal I18n.t('teams.memberships.flashes.destroy.creator_forbidden'), flash[:error]
  end

  # T1B: o criador é sempre moderador da equipe. A tela esconde o cargo dele; o servidor recusa o pedido
  # forjado, pela edição ou pelo "adicionar" (que acha o vínculo existente).
  test "T1B: o cargo do criador da equipe não muda pela página da equipe" do
    creator = User.create!(email: "team-user-creator-#{SecureRandom.hex(4)}@example.com", name: "Creator", role: "user", password: "123456", password_confirmation: "123456")
    manager = User.create!(email: "team-user-co-manager-#{SecureRandom.hex(4)}@example.com", name: "Co Manager", role: "user", password: "123456", password_confirmation: "123456")
    team = Team.create!(name: "Equipe Criador #{SecureRandom.hex(4)}", creator: creator, updater: creator)
    team.team_users.create!(user: creator, is_group_mod: true)
    team.team_users.create!(user: manager, is_group_mod: true)

    sign_in manager

    patch team_team_user_path(team, creator), params: { team_user: { user_id: creator.id, is_group_mod: "0" } }

    assert_redirected_to team_path(team)
    assert_equal I18n.t("teams.memberships.flashes.update.creator_forbidden"), flash[:error]
    assert_equal true, team.team_users.find_by!(user: creator).is_group_mod

    assert_no_difference("TeamUser.count") do
      post team_team_users_path(team), params: { team_user: { user_id: creator.id, is_group_mod: "0" } }
    end

    assert_redirected_to team_path(team)
    assert_equal I18n.t("teams.memberships.flashes.update.creator_forbidden"), flash[:error]
    assert_equal true, team.team_users.find_by!(user: creator).is_group_mod
  end

  test "T1B: sem o campo de cargo, o vínculo é de membro (false, não nulo)" do
    manager = User.create!(email: "team-user-nil-manager-#{SecureRandom.hex(4)}@example.com", name: "Nil Manager", role: "user", password: "123456", password_confirmation: "123456")
    member = User.create!(email: "team-user-nil-member-#{SecureRandom.hex(4)}@example.com", name: "Nil Member", role: "user", password: "123456", password_confirmation: "123456")
    team = Team.create!(name: "Equipe Sem Cargo #{SecureRandom.hex(4)}", creator: manager, updater: manager)
    team.team_users.create!(user: manager, is_group_mod: true)

    sign_in manager

    post team_team_users_path(team), params: { team_user: { user_id: member.id } }
    assert_equal false, team.team_users.find_by!(user: member).is_group_mod

    team.team_users.find_by!(user: member).update!(is_group_mod: true)
    patch team_team_user_path(team, member), params: { team_user: { user_id: member.id } }
    assert_equal false, team.team_users.find_by!(user: member).is_group_mod
  end
end