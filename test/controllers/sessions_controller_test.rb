require "test_helper"

# Testa a tela e o fluxo de login de verdade, pelas rotas do Devise.
# Por isso aqui não se usa o atalho `sign_in`.
class SessionsControllerTest < ActionDispatch::IntegrationTest
  test "B24: login pelo Devise com user[email] e user[password] redireciona para o perfil" do
    user = User.create!(
      email: "devise-login-#{SecureRandom.hex(4)}@example.com",
      name: "Devise Login",
      role: "user",
      password: "123456",
      password_confirmation: "123456"
    )

    post user_session_path, params: {
      user: {
        email: user.email,
        password: "123456"
      }
    }

    assert_redirected_to user_path(user)

    follow_redirect!

    assert_response :success
  end

  test "B24: login com senha errada não autentica e mantém a tela de login" do
    user = User.create!(
      email: "devise-wrong-password-#{SecureRandom.hex(4)}@example.com",
      name: "Devise Wrong Password",
      role: "user",
      password: "123456",
      password_confirmation: "123456"
    )

    post user_session_path, params: {
      user: {
        email: user.email,
        password: "senha-errada"
      }
    }

    assert_select "form[action='#{user_session_path}']"

    get user_path(user)

    assert_redirected_to new_user_session_path
  end

  test "new clears stale session and renders login page" do
    user = User.create!(
      email: "stale-session-#{SecureRandom.hex(4)}@example.com",
      name: "Stale Session",
      role: "user",
      password: "123456",
      password_confirmation: "123456"
    )

    post user_session_path, params: {
      user: {
        email: user.email,
        password: "123456"
      }
    }

    assert_redirected_to user_path(user)

    user.delete

    get new_user_session_path

    assert_response :success
    assert_select "form[action='#{user_session_path}']"
  end
end
