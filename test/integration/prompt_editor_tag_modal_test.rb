require "test_helper"

# B4 (T31): o modal de etiquetas do editor busca, cria e marca etiquetas. O limite vem do servidor
# (data-max-tags = Prompt::MAX_TAGS), e não de um número fixo no JS, e o servidor recusa a etiqueta além dele.
# A prova no navegador (busca, criar, teclado e limite) está no relatório da T31.
class PromptEditorTagModalTest < ActionDispatch::IntegrationTest
  setup do
    @token = SecureRandom.hex(4)
    @author = User.create!(email: "b4-tags-#{@token}@example.com", name: "B4 Etiquetas", role: "user",
                           password: "123456", password_confirmation: "123456")
    @category = Category.create!(name: "Categoria B4 #{@token}", creator: @author, updater: @author)
    sign_in @author
  end

  test "B4: o editor traz do servidor o limite de etiquetas e o caminho de criar, sem limite fixo no JS" do
    prompt = Prompt.create!(prompt_form(title: "Prompt B4 #{@token}").merge(creator: @author, updater: @author))

    [ new_prompt_path, edit_prompt_path(prompt) ].each do |path|
      get path

      assert_response :success
      root = Nokogiri::HTML5(response.body).at_css("#prompt-form-app")
      assert_equal Prompt::MAX_TAGS.to_s, root["data-max-tags"], path
      assert_equal tags_path, root["data-tags-path"], path
      assert_equal Tag::NAME_MAX_LENGTH.to_s, root.at_css("[aria-labelledby=tag-modal-title] input[type=search]")["maxlength"], path
      assert_no_match(/maxTags:\s*\d/, response.body, "limite de etiquetas fixo no JS (#{path})")
    end
  end

  test "B4: a etiqueta criada pelo editor conta no limite: além de Prompt::MAX_TAGS, o servidor recusa (422)" do
    tag_ids = Array.new(Prompt::MAX_TAGS + 1) do |index|
      post tags_path, params: { tag: { name: "limite #{@token} #{index}" } }, as: :json
      assert_response :created
      response.parsed_body["id"]
    end

    assert_no_difference -> { Prompt.count } do
      post prompts_path, params: { prompt: prompt_form(tag_ids: tag_ids) }
    end
    assert_response :unprocessable_entity

    post prompts_path, params: { prompt: prompt_form(tag_ids: tag_ids.first(Prompt::MAX_TAGS)) }

    prompt = Prompt.find_by!(title: "Prompt B4 #{@token}")
    assert_redirected_to prompt_path(prompt)
    assert_equal tag_ids.first(Prompt::MAX_TAGS).sort, prompt.tag_ids.sort
  end

  private

  def prompt_form(overrides = {})
    { title: "Prompt B4 #{@token}", description: "Descricao B4", content: "Conteudo B4", category_id: @category.id,
      is_anonymous: false, visibility: "public", tag_ids: [], team_ids: [] }.merge(overrides)
  end
end
