require "test_helper"

# T20 (B1): o formulário de usuário com erro responde 422 (com 200, o Turbo descarta a resposta e nada
# muda na tela) e mostra os erros numa lista com role="alert", com a dica do tamanho mínimo da senha.
# Fica como teste de integração até a infraestrutura de testes de sistema chegar (T61).
class UserFormErrorsTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze

  test "B1: admin cria usuário com senha curta e vê o erro" do
    sign_in create_user("admin")

    get new_user_path

    assert_response :success
    assert_password_hint

    short_password = "a" * (Devise.password_length.min - 1)
    attributes = { name: "Pessoa Nova", email: "b1-nova-#{SecureRandom.hex(4)}@example.com", role: "user",
                   password: short_password, password_confirmation: short_password }

    assert_no_difference("User.count") do
      post users_path, params: { user: attributes }
    end

    assert_response :unprocessable_entity
    password_errors = User.new(attributes).tap(&:valid?).errors.full_messages_for(:password)
    assert_not_empty password_errors
    assert_select "[role=alert]", 1
    password_errors.each do |message|
      assert_select "[role=alert] li", { text: message, count: 1 }, "erro da senha fora do [role=alert]"
    end
    assert_password_hint
  end

  test "B1: a edição com erro mostra o erro em role=alert" do
    target = create_user("user")
    sign_in create_user("admin")

    patch user_path(target), params: { user: { email: "email-invalido" } }

    assert_response :unprocessable_entity
    assert_select "[role=alert]", 1
    email_errors = User.new(email: "email-invalido").tap(&:valid?).errors.full_messages_for(:email)
    assert_not_empty email_errors
    email_errors.each { |message| assert_select "[role=alert] li", text: message, count: 1 }
  end

  test "B1: o formulário de usuário tem campo de e-mail e nenhum style quebrado" do
    sign_in create_user("admin")

    get new_user_path

    email_input = Nokogiri::HTML5(response.body).at_css("form[action='#{users_path}'] input[name='user[email]']")
    assert email_input, "campo de e-mail não encontrado"
    assert_equal "email", email_input["type"]
    assert_equal "email", email_input["autocomplete"]
    # `<% max_width %>` sem `=` gerava `max-width: ;`.
    assert_no_match(/max-width:\s*;/, response.body)
  end

  private

  def create_user(role)
    User.create!(email: "b1-#{role}-#{SecureRandom.hex(4)}@example.com", name: "B1 #{role}", role: role,
                 password: PASSWORD, password_confirmation: PASSWORD)
  end

  def assert_password_hint
    hint = I18n.t("users.form.password_hint", minimum: Devise.password_length.min)
    assert_select "#user_password_hint", text: /#{Regexp.escape(hint)}/
    assert_select "input[name='user[password]'][aria-describedby='user_password_hint']"
  end
end
