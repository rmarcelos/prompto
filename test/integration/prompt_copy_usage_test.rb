require "test_helper"

# T33 (B7): o JS de copiar registra o uso pelo caminho que a página entrega: data-usage-path no botão de copiar do
# card e na raiz #prompt-form-app do editor (atributo estático, fora do template do Vue, como o data-copy-content).
# O caminho só vai para quem pode registrar o uso (PromptPolicy#use?): o autor, que não conta, recebe o atributo
# vazio, e o JS não chama o servidor. O texto copiado (data-copy-text e data-copy-content, T23) não muda.
class PromptCopyUsageTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @author = create_user("autor-#{token}")
    @reader = create_user("leitor-#{token}")
    category = Category.create!(name: "Categoria uso #{token}", creator: @author, updater: @author)
    @prompt = Prompt.create!(title: "Prompt uso #{token}", description: "Descricao", content: "<p>Linha 1</p><p>Linha 2</p>",
                             category: category, visibility: "public", is_anonymous: false, creator: @author, updater: @author)
  end

  test "B7: o card leva o caminho do uso para quem não é o autor, e não para o autor" do
    { @reader => prompt_usage_path(@prompt), @author => "" }.each do |user, expected_path|
      sign_in user
      get prompts_path(query: @prompt.title)

      button = card_for(@prompt).at_css(".copy-prompt-btn")
      assert_equal expected_path, button["data-usage-path"].to_s, user.name
      assert_equal "Linha 1\nLinha 2", button["data-copy-text"], user.name
      sign_out user
    end
  end

  test "B7: o card do perfil do autor também leva o caminho do uso para quem o visita" do
    sign_in @reader

    get user_path(@author)

    assert_equal prompt_usage_path(@prompt), card_for(@prompt).at_css(".copy-prompt-btn")["data-usage-path"]
  end

  test "B7: o editor leva o caminho do uso para o leitor, e não para o autor nem num prompt novo" do
    sign_in @reader
    get prompt_path(@prompt)
    assert_equal prompt_usage_path(@prompt), editor_root["data-usage-path"]
    assert_equal "Linha 1\nLinha 2", editor_root["data-copy-content"]
    sign_out @reader

    sign_in @author
    [ prompt_path(@prompt), edit_prompt_path(@prompt), new_prompt_path ].each do |path|
      get path
      assert_response :success
      assert_equal "", editor_root["data-usage-path"].to_s, path
    end
  end

  private

  def card_for(prompt)
    document = Nokogiri::HTML5(response.body)
    document.css("article.custom-card").find { |card| card.at_css("a.card-title-link")&.text&.strip == prompt.title }.tap do |card|
      assert card, "card de #{prompt.title} não encontrado"
    end
  end

  def editor_root
    Nokogiri::HTML5(response.body).at_css("#prompt-form-app")
  end

  def create_user(handle)
    User.create!(email: "copia-uso-#{handle}@example.com", name: "Copia #{handle}", role: "user",
                 password: "123456", password_confirmation: "123456")
  end
end
