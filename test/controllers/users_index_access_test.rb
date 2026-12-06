require "test_helper"

# T13 (S2, D6): /users lista nome, e-mail e papel de todos, então é só para admin. Quem não é admin
# volta para a página anterior (ou o início) com o aviso padrão, sem laço de redirecionamento.
class UsersIndexAccessTest < ActionDispatch::IntegrationTest
  test "S2: usuário comum não acessa /users" do
    regular = create_user("user", "comum")
    listed = create_user("user", "listado")
    sign_in regular

    get users_path

    assert_redirected_to root_path
    assert_equal I18n.t("flashes.forbidden"), flash[:error]
    assert_not_includes response.body, listed.email
  end

  test "S2: moderador também não acessa /users" do
    sign_in create_user("moderator", "moderador")

    get users_path

    assert_redirected_to root_path
    assert_equal I18n.t("flashes.forbidden"), flash[:error]
  end

  test "S2: JSON também é negado (403)" do
    sign_in create_user("user", "comum")

    get users_path, as: :json

    assert_response :forbidden
  end

  # D6: nenhum botão que leve a uma página que a pessoa não pode abrir. O "Cancelar" do formulário de
  # perfil apontava para /users.
  test "o dono comum no próprio formulário de perfil não tem link para /users" do
    owner = create_user("user", "dono")
    sign_in owner

    get edit_user_path(owner)

    assert_response :success
    assert_select "a[href='#{users_path}']", 0
    assert_select "a[href='#{user_path(owner)}']", text: I18n.t("common.cancel"), count: 1
  end

  test "admin acessa /users e vê os e-mails" do
    listed = create_user("user", "listado")
    sign_in create_user("admin", "admin")

    get users_path

    assert_response :success
    assert_includes response.body, listed.email
  end

  test "/users negado volta para a página anterior do mesmo site" do
    sign_in create_user("user", "comum")

    get users_path, headers: { "HTTP_REFERER" => "http://www.example.com#{prompts_path}" }

    assert_redirected_to "http://www.example.com#{prompts_path}"
    assert_equal I18n.t("flashes.forbidden"), flash[:error]
  end

  # A página anterior pode ser o próprio /users (aba antiga de quem deixou de ser admin, paginação).
  # Voltar para ela seria um laço; o destino passa a ser o início, que leva ao perfil, onde o aviso aparece.
  test "/users negado não entra em laço e o aviso chega à página final" do
    regular = create_user("user", "comum")
    sign_in regular

    get users_path(page: 2), headers: { "HTTP_REFERER" => "http://www.example.com#{users_path}" }
    assert_redirected_to root_path

    follow_redirect!
    assert_redirected_to user_path(regular)

    follow_redirect!
    assert_response :success
    assert_includes response.body, I18n.t("flashes.forbidden")
  end

  private

  def create_user(role, label)
    User.create!(email: "users-index-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Users Index #{label}",
                 role: role, password: "123456", password_confirmation: "123456")
  end
end
