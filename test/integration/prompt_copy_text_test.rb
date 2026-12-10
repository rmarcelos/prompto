require "test_helper"

# T23 (B6): os botões de copiar levam o texto puro do prompt em atributo data-*, como texto normal (o ERB já
# escapa): o do card em data-copy-text e o do editor em data-copy-content, na raiz #prompt-form-app (atributo
# estático, fora do template do Vue). Com o `j` (escape_javascript) no atributo, o texto copiado vinha com
# barras invertidas ou entidades literais e sem as quebras de linha. O texto que o autor copia enquanto edita
# sai do JS (htmlToPlainText, em _vue_app), com a mesma regra do helper; a prova está no relatório da T23.
class PromptCopyTextTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze
  CONTENT = %(<p>Linha 1: it's "aspas" &amp; mais</p><p>Linha 2</p><ul><li>item A</li><li>item B</li></ul>) +
            "<ol><li>primeiro</li><li>segundo</li></ol>"
  EXPECTED = %(Linha 1: it's "aspas" & mais\nLinha 2\n- item A\n- item B\n1. primeiro\n2. segundo)
  DESCRIPTION = %(Descrição com it's "aspas" & mais)

  setup do
    token = SecureRandom.hex(4)
    @author = create_user("autor-#{token}")
    @viewer = create_user("leitor-#{token}")
    category = Category.create!(name: "Categoria B6 #{token}", creator: @author, updater: @author)
    @prompt = Prompt.create!(title: "Prompt B6 #{token}", description: DESCRIPTION, content: CONTENT, category: category,
                             visibility: "public", is_anonymous: false, creator: @author, updater: @author)
  end

  test "B6: o card leva o texto puro no data-copy-text, sem barras invertidas, e o mesmo texto no resumo" do
    sign_in @viewer

    get prompts_path(query: @prompt.title)

    assert_response :success
    card = card_for(@prompt)
    assert_equal EXPECTED, card.at_css(".copy-prompt-btn")["data-copy-text"]
    assert_equal EXPECTED.squish, card.at_css(".content-text").text.squish
    assert_equal DESCRIPTION, card.at_css(".info-prompt-btn")["data-info-text"]
  end

  test "B6: o editor leva o texto puro no data-copy-content para quem só lê" do
    sign_in @viewer

    get prompt_path(@prompt)

    assert_response :success
    assert_equal EXPECTED, editor_root["data-copy-content"]
  end

  # Só confere o atributo. O que o autor copia sai do HTML atual do editor, pelo JS (htmlToPlainText); o
  # data-copy-content é a reserva e a base do collapseRepeatedPromptCopy. A cópia pelo JS está provada no
  # navegador (relatório da T23); o teste de sistema dela fica para a T61.
  test "B6: a página do autor, em show e edit, também traz o texto puro salvo no data-copy-content" do
    sign_in @author

    [ prompt_path(@prompt), edit_prompt_path(@prompt) ].each do |path|
      get path

      assert_response :success
      assert_equal EXPECTED, editor_root["data-copy-content"], path
    end
  end

  private

  def create_user(handle)
    User.create!(email: "b6-#{handle}@example.com", name: "Usuário #{handle}", role: "user",
                 password: PASSWORD, password_confirmation: PASSWORD)
  end

  def html
    Nokogiri::HTML5(response.body)
  end

  def card_for(prompt)
    card = html.css("article.custom-card").find { |article| article.at_css("a.card-title-link")&.text == prompt.title }
    assert card, "card do prompt #{prompt.title} não encontrado"
    card
  end

  def editor_root
    root = html.at_css("#prompt-form-app")
    assert root, "raiz do editor (#prompt-form-app) não encontrada"
    root
  end
end
