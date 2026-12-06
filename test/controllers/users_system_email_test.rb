require "test_helper"

# T1B: sem a conta system no banco, quem gravasse o e-mail dela viraria o system e herdaria o conteúdo
# das próximas exclusões. Pelas telas, nem o admin cadastra esse e-mail nem a pessoa troca o próprio
# e-mail para ele.
class UsersSystemEmailTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze

  test "T1B: admin não cadastra usuário com o e-mail do system" do
    sign_in create_user("admin")

    assert_no_difference("User.count") do
      post users_path, params: { user: { name: "Impostor", email: " System@App.Local ", role: "user",
                                         password: PASSWORD, password_confirmation: PASSWORD } }
    end
    assert_not User.exists?(email: User::SYSTEM_EMAIL)
  end

  test "T1B: ninguém troca o próprio e-mail para o do system, nem com a senha atual" do
    owner = create_user("user")
    original_email = owner.email
    sign_in owner

    patch user_path(owner), params: { user: { email: "SYSTEM@app.local ", current_password: PASSWORD } }

    assert_response :unprocessable_entity
    assert_equal original_email, owner.reload.email
    assert_not owner.system_user?
  end

  private

  def create_user(role)
    User.create!(email: "users-system-email-#{role}-#{SecureRandom.hex(4)}@example.com", name: "System Email #{role}",
                 role: role, password: PASSWORD, password_confirmation: PASSWORD)
  end
end
