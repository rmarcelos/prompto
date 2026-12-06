require "test_helper"

# T2B: as etiquetas só ficam gravadas quando o prompt é salvo. Num prompt já salvo, `tag_ids=` grava os
# prompt_tags na hora; feito antes do `save!` e fora da transação, um update com erro respondia 422,
# mas deixava as etiquetas novas no banco.
class PromptTagsUpdateTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @author = User.create!(email: "t2b-#{token}@example.com", name: "T2B Autor", role: "user",
                           password: "123456", password_confirmation: "123456")
    @category = Category.create!(name: "Categoria T2B #{token}", color: "#123456", creator: @author, updater: @author)
    @old_tag, *@new_tags = Array.new(Prompt::MAX_TAGS + 1) do |index|
      Tag.create!(name: "t2b-#{token}-#{index}", creator: @author, updater: @author)
    end
    @prompt = Prompt.create!(title: "Prompt T2B", description: "Descricao T2B", content: "Conteudo T2B",
                             category: @category, visibility: "public", is_anonymous: false,
                             creator: @author, updater: @author, tags: [ @old_tag ])
    sign_in @author
  end

  test "T2B: update com erro em outro campo responde 422 e mantém no banco as etiquetas de antes" do
    new_tag_ids = @new_tags.first(2).map(&:id)

    patch prompt_path(@prompt), params: { prompt: prompt_form(tag_ids: new_tag_ids, visibility: "team", team_ids: []) }

    assert_response :unprocessable_entity
    assert_equal [ @old_tag.id ], @prompt.reload.tag_ids
    # O formulário volta com as etiquetas que a pessoa escolheu, para ela corrigir só o erro.
    assert_select "[data-selected-tag-ids=?]", new_tag_ids.map(&:to_s).to_json
  end

  test "T2B: update com mais etiquetas que o limite responde 422 e mantém no banco as etiquetas de antes" do
    too_many_tag_ids = [ @old_tag, *@new_tags ].map(&:id)
    assert_operator too_many_tag_ids.size, :>, Prompt::MAX_TAGS

    patch prompt_path(@prompt), params: { prompt: prompt_form(tag_ids: too_many_tag_ids) }

    assert_response :unprocessable_entity
    assert_select "[role=alert] li", Prompt.new(tags: [ @old_tag, *@new_tags ]).tap(&:valid?).errors.full_messages_for(:tags).first.squish
    assert_equal [ @old_tag.id ], @prompt.reload.tag_ids
  end

  test "T2B: update válido troca as etiquetas" do
    new_tag_ids = @new_tags.first(2).map(&:id)

    patch prompt_path(@prompt), params: { prompt: prompt_form(title: "Prompt T2B editado", tag_ids: new_tag_ids) }

    assert_redirected_to prompt_path(@prompt)
    assert_equal "Prompt T2B editado", @prompt.reload.title
    assert_equal new_tag_ids.sort, @prompt.tag_ids.sort
  end

  test "T2B: create válido grava as etiquetas" do
    tag_ids = @new_tags.first(2).map(&:id)

    assert_difference("PromptTag.count", 2) do
      post prompts_path, params: { prompt: prompt_form(title: "Prompt T2B novo", tag_ids: tag_ids) }
    end

    prompt = Prompt.find_by!(title: "Prompt T2B novo")
    assert_redirected_to prompt_path(prompt)
    assert_equal tag_ids.sort, prompt.tag_ids.sort
  end

  private

  def prompt_form(overrides)
    { title: "Prompt T2B", description: "Descricao T2B", content: "Conteudo T2B", category_id: @category.id,
      is_anonymous: false, visibility: "public", tag_ids: [], team_ids: [] }.merge(overrides)
  end
end
