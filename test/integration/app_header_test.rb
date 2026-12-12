require "test_helper"

class AppHeaderTest < ActionDispatch::IntegrationTest
  test "login page does not render the global header" do
    get new_user_session_path

    assert_response :success
    assert_not_includes response.body, I18n.t("layouts.header.help")
    assert_not_includes response.body, "app-header__nav"
  end

  # T29: o header não tem ramo de visitante (o link "Entrar" saiu) e usa current_user direto. Este teste
  # abre como visitante todas as páginas GET do Rails sem parâmetro na URL: se alguma voltar a mostrar o
  # header, ele quebra, e o ramo de visitante teria de voltar. Antes da T29, o /help mostrava.
  test "T29: nenhuma página aberta a visitante mostra o header" do
    paths = Rails.application.routes.routes
                 .select { |route| route.verb.include?("GET") && route.path.required_names.empty? }
                 .map { |route| route.path.spec.to_s.delete_suffix("(.:format)") }
                 .reject { |path| path.start_with?("/rails/") }
                 .uniq

    assert_includes paths, new_user_session_path

    paths.each do |path|
      get path

      assert_not response.body.include?('<header class="app-header"'), "#{path} mostrou o header para visitante"
    end
  end

  # B13 (D6): /teams é aberto a qualquer logado, então o menu "Times" aparece para todos os papéis. Antes
  # ele só aparecia para o admin, e o comum só chegava a /teams pela URL ou pelo perfil. "Usuários"
  # continua só para quem abre /users (admin, S2).
  test "B13: usuário comum vê Prompts, Times e Ajuda no header, mas não Usuários" do
    sign_in create_user("user")
    get prompts_path

    assert_response :success
    assert_header_link prompts_path, I18n.t("layouts.header.prompts")
    assert_header_link teams_path, I18n.t("layouts.header.teams")
    assert_header_link "/help/", I18n.t("layouts.header.help")
    assert_header_link users_path, I18n.t("layouts.header.users"), count: 0
    assert_includes response.body, I18n.t("prompts.new.title")

    # O menu não leva a uma página negada.
    get teams_path
    assert_response :success
  end

  test "B13: moderador vê Times no header, mas não Usuários" do
    sign_in create_user("moderator")
    get prompts_path

    assert_response :success
    assert_header_link teams_path, I18n.t("layouts.header.teams")
    assert_header_link users_path, I18n.t("layouts.header.users"), count: 0
  end

  test "B13: admin vê Usuários e Times no header, e os dois abrem" do
    sign_in create_user("admin")
    get prompts_path

    assert_response :success
    assert_header_link users_path, I18n.t("layouts.header.users")
    assert_header_link teams_path, I18n.t("layouts.header.teams")

    get users_path
    assert_response :success
    get teams_path
    assert_response :success
  end

  # T32 (D3): a página "Categorias e etiquetas" é de admin e moderador; o link fica no menu do usuário e só aparece
  # para quem a abre.
  test "T32: o menu do usuário leva a Categorias e etiquetas só para admin e moderador" do
    %w[admin moderator].each do |role|
      sign_in create_user(role)
      get prompts_path

      assert_response :success
      assert_select ".app-user-menu__dropdown a.dropdown-item[href=?]", categories_path, text: I18n.t("layouts.user_menu.taxonomies")

      get categories_path
      assert_response :success
    end

    sign_in create_user("user")
    get prompts_path

    assert_response :success
    assert_select ".app-user-menu__dropdown a[href=?]", categories_path, count: 0
    assert_not_includes response.body, I18n.t("layouts.user_menu.taxonomies")
  end

  test "admin sees prompts, users, teams and help in the global header" do
    admin = User.create!(email: "header-admin@example.com", name: "Header Admin", role: "admin", password: "123456", password_confirmation: "123456")

    sign_in admin
    get prompts_path

    assert_response :success
    assert_includes response.body, I18n.t("layouts.header.prompts")
    assert_includes response.body, I18n.t("layouts.header.users")
    assert_includes response.body, I18n.t("layouts.header.teams")
    assert_includes response.body, I18n.t("layouts.header.help")
    assert_includes response.body, I18n.t("prompts.new.title")
    assert_select "a.app-header__nav-link[href=?]", "/help/"
  end

  test "B14: o CSS do header não tem a linha '# box-shadow', que não é comentário CSS" do
    user = User.create!(email: "header-b14@example.com", name: "Header B14", role: "user", password: "123456", password_confirmation: "123456")

    sign_in user
    get prompts_path

    assert_response :success
    assert_select "header.app-header"
    assert_not_includes response.body, "# box-shadow"
  end

  private

  def create_user(role)
    User.create!(email: "header-b13-#{role}-#{SecureRandom.hex(4)}@example.com", name: "Header B13 #{role}", role: role,
                 password: "123456", password_confirmation: "123456")
  end

  def assert_header_link(path, label, count: 1)
    assert_select "header.app-header nav a.app-header__nav-link[href=?]", path, { text: label, count: count },
                  "link #{label} (#{path}) no header"
  end
end
