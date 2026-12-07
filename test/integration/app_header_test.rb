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

  test "regular user sees prompts and help but not admin menus in the global header" do
    user = User.create!(email: "header-user@example.com", name: "Header User", role: "user", password: "123456", password_confirmation: "123456")

    sign_in user
    get prompts_path

    assert_response :success
    assert_includes response.body, I18n.t("layouts.header.prompts")
    assert_includes response.body, I18n.t("layouts.header.help")
    assert_includes response.body, I18n.t("prompts.new.title")
    assert_not_includes response.body, I18n.t("layouts.header.users")
    assert_not_includes response.body, I18n.t("layouts.header.teams")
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
end
