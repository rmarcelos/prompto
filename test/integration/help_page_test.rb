require "test_helper"

# B8/T26: o construtor de blocos da Ajuda saiu (D1). Até a T29 publicar a Ajuda em Starlight,
# /help é só a página estática, aberta para visitante e para quem está logado.
class HelpPageTest < ActionDispatch::IntegrationTest
  test "B8: /help abre para visitante e para admin só com o conteúdo estático, sem o editor de blocos" do
    get help_path
    assert_response :success
    assert_select "h1", I18n.t("help.show.title")

    admin = User.create!(email: "help-admin-#{SecureRandom.hex(4)}@example.com", name: "Help Admin", role: "admin",
                         password: "senha-segura-123", password_confirmation: "senha-segura-123")
    sign_in admin
    get help_path(edit: true)

    assert_response :success
    assert_select "h1", I18n.t("help.show.title")
    assert_select "h2", "Como fazer um bom prompt"
    assert_no_match(/help_grid_editor|dompurify/, response.body, "o importmap ainda carrega o editor de blocos")
    assert_not ActiveRecord::Base.connection.table_exists?(:help_blocks)
    assert_not ActiveRecord::Base.connection.table_exists?(:help_guide_drafts)
  end
end
