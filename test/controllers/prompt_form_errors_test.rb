require "test_helper"

# T20 (B1): criar ou editar prompt com erro responde 422 e mostra o erro uma vez, na lista com
# role="alert" no topo do editor (antes do formulário).
# T21 (B3): esse é o único bloco de erros da página; o segundo, dentro do formulário (`error-explanation`),
# repetia cada mensagem.
class PromptFormErrorsTest < ActionDispatch::IntegrationTest
  setup do
    @token = SecureRandom.hex(4)
    @author = User.create!(email: "b1-prompt-#{@token}@example.com", name: "B1 Prompt", role: "user",
                           password: "123456", password_confirmation: "123456")
    @category = Category.create!(name: "Categoria B1 #{@token}", color: "#123456", creator: @author, updater: @author)
    # Visibilidade "equipe" sem equipe marcada: um erro com mensagem traduzida (as de "em branco" ainda
    # saem como "Translation missing" no pt-BR, B23/T27).
    @teams_error = Prompt.new(visibility: "team", selected_team_ids_for_validation: [])
                         .tap(&:valid?).errors.full_messages_for(:teams).first
    sign_in @author
  end

  test "B1: create de prompt inválido responde 422 e mostra o erro uma vez no topo" do
    assert_no_difference("Prompt.count") do
      post prompts_path, params: { prompt: prompt_form(visibility: "team", team_ids: []) }
    end

    assert_response :unprocessable_entity
    assert_form_error_on_top @teams_error
  end

  test "B1: update de prompt inválido responde 422 e mostra o erro uma vez no topo" do
    prompt = create_prompt

    patch prompt_path(prompt), params: { prompt: prompt_form(title: "Título novo", visibility: "team", team_ids: []) }

    assert_response :unprocessable_entity
    assert_form_error_on_top @teams_error
    assert_equal [ "Prompt B1", "public" ], [ prompt.reload.title, prompt.visibility ]
  end

  test "B3: create de prompt inválido mostra cada erro uma vez só, num único alerta" do
    tags = Array.new(Prompt::MAX_TAGS + 1) do |index|
      Tag.create!(name: "b3-#{@token}-#{index}", creator: @author, updater: @author)
    end
    tags_error = Prompt.new(tags: tags).tap(&:valid?).errors.full_messages_for(:tags).first

    assert_no_difference("Prompt.count") do
      post prompts_path, params: { prompt: prompt_form(visibility: "team", team_ids: [], tag_ids: tags.map(&:id)) }
    end

    assert_response :unprocessable_entity
    assert_each_error_once_in_single_alert [ @teams_error, tags_error ]
  end

  # Sem etiquetas a mais aqui: no update, `tag_ids=` grava na hora, antes da validação.
  test "B3: update de prompt inválido mostra cada erro uma vez só, num único alerta" do
    prompt = create_prompt
    description_error = Prompt.new(description: "").tap(&:valid?).errors.full_messages_for(:description).first

    patch prompt_path(prompt), params: { prompt: prompt_form(description: "", visibility: "team", team_ids: []) }

    assert_response :unprocessable_entity
    assert_each_error_once_in_single_alert [ @teams_error, description_error ]
    assert_equal [ "Descricao B1", "public" ], [ prompt.reload.description, prompt.visibility ]
  end

  private

  def create_prompt
    Prompt.create!(title: "Prompt B1", description: "Descricao B1", content: "Conteudo B1", category: @category,
                   visibility: "public", is_anonymous: false, creator: @author, updater: @author)
  end

  def prompt_form(overrides)
    { title: "Prompt B1", description: "Descricao B1", content: "Conteudo B1", category_id: @category.id,
      is_anonymous: false, visibility: "public", tag_ids: [], team_ids: [] }.merge(overrides)
  end

  def assert_form_error_on_top(message)
    assert_not_nil message
    assert_select "[role=alert]", 1
    assert_select "[role=alert] li", { text: message, count: 1 }, "o erro deve aparecer uma vez na lista do topo"
    # No topo: antes do formulário do editor e fora dele.
    assert_operator response.body.index('role="alert"'), :<, response.body.index('ref="promptForm"')
    assert_select "form [role=alert]", 0
  end

  # Um só bloco de erros: cada mensagem está no único role="alert" e não se repete em nenhum outro lugar
  # do texto da página (os <script> de dados e traduções ficam de fora da contagem). Os espaços são
  # normalizados porque o HTML junta as quebras de linha das mensagens "Translation missing" (B23/T27).
  def assert_each_error_once_in_single_alert(messages)
    assert_select "[role=alert]", 1

    messages.each do |message|
      assert_not_nil message
      assert_select "[role=alert] li", { text: message.squish, count: 1 }
      assert_equal 1, visible_page_text.scan(message.squish).size, "o erro \"#{message}\" deve aparecer uma vez só na página"
    end
  end

  def visible_page_text
    body = document_root_element.at_css("body").dup
    body.css("script").each(&:remove)
    body.text.squish
  end
end
