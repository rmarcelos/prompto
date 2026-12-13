require "test_helper"

# T36 (D2): entrar num time (pela página dele ou pelo perfil) é sempre como membro, e o cargo de quem já participa não
# muda. O criador é sempre moderador e não sai (T1B).
class TeamTest < ActiveSupport::TestCase
  setup do
    token = SecureRandom.hex(4)
    @creator = create_user("t36-modelo-criador-#{token}")
    @user = create_user("t36-modelo-pessoa-#{token}")
    @team = Team.create!(name: "Equipe T36 modelo #{token}", creator: @creator, updater: @creator)
    @team.team_users.create!(user: @creator, is_group_mod: true)
  end

  test "T36: join entra como membro e não muda o cargo nem duplica o vínculo de quem já participa" do
    assert_difference("TeamUser.count", 1) { @team.join(@user) }
    assert_equal false, @team.team_users.find_by!(user: @user).is_group_mod

    @team.team_users.find_by!(user: @user).update!(is_group_mod: true)
    assert_no_difference("TeamUser.count") { @team.join(@user) }
    assert_equal true, @team.team_users.find_by!(user: @user).is_group_mod
  end

  # Dado antigo: o criador sem vínculo volta como moderador, como no perfil (Users::TeamMembershipSync).
  test "T36: o criador sem vínculo volta ao time como moderador" do
    @team.team_users.find_by!(user: @creator).destroy!

    @team.join(@creator)

    assert_equal true, @team.team_users.find_by!(user: @creator).is_group_mod
  end

  test "T36: leave tira o vínculo, e o criador não sai" do
    @team.team_users.create!(user: @user, is_group_mod: true)

    assert_difference("TeamUser.count", -1) { @team.leave(@user) }
    assert_no_difference("TeamUser.count") { @team.leave(@user) }
    assert_no_difference("TeamUser.count") { @team.leave(@creator) }
    assert @team.created_by?(@creator)
    assert_not @team.created_by?(@user)
    assert_not @team.created_by?(nil)
  end

  private

  def create_user(handle)
    User.create!(email: "#{handle}@example.com", name: handle, role: "user", password: "123456", password_confirmation: "123456")
  end
end
