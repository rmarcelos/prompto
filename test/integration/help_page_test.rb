require "test_helper"

# T29 (D1): a Ajuda é o site estático em Starlight (docs/), copiado para public/help na imagem de
# produção e servido pelo ActionDispatch::Static, fora das rotas. Estes testes não dependem de
# public/help existir: o CI não gera a Ajuda antes dos testes.
class HelpPageTest < ActionDispatch::IntegrationTest
  setup do
    @admin = User.create!(email: "help-admin-#{SecureRandom.hex(4)}@example.com", name: "Help Admin", role: "admin",
                          password: "senha-segura-123", password_confirmation: "senha-segura-123")
  end

  test "T29: /help não é rota do Rails e o link Ajuda do header aponta para /help/, sem Turbo" do
    assert_raises(ActionController::RoutingError) { Rails.application.routes.recognize_path("/help") }

    sign_in @admin
    get prompts_path

    assert_response :success
    assert_select "header.app-header a[href=?]", "/help/", text: I18n.t("layouts.header.help")
    # Com o Turbo, o clique faria duas requisições: o fetch do Turbo e a carga normal da página estática.
    assert_select "header.app-header a[href=?][data-turbo=?]", "/help/", "false"
  end

  # B8/T26: o construtor de blocos saiu. O importmap do layout vale para todas as páginas.
  test "B8: nenhuma página carrega o editor de blocos da Ajuda e as tabelas dele não existem" do
    sign_in @admin
    get prompts_path

    assert_response :success
    assert_no_match(/help_grid_editor|dompurify/, response.body, "o importmap ainda carrega o editor de blocos")
    assert_not ActiveRecord::Base.connection.table_exists?(:help_blocks)
    assert_not ActiveRecord::Base.connection.table_exists?(:help_guide_drafts)
  end
end
