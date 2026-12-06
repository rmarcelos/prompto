require "test_helper"

# T16 (S9): prompt_author_label é a única fonte do nome do autor de um prompt nas telas (cards, editor,
# comentários do perfil). Num prompt anônimo, o nome real só vai para o próprio autor.
class PromptAuthorHelperTest < ActionView::TestCase
  setup do
    token = SecureRandom.hex(4)
    @author = create_user("autor-#{token}", "Autor Helper #{token}")
    @viewer = create_user("leitor-#{token}", "Leitor Helper #{token}")
    @category = Category.create!(name: "Categoria helper #{token}", color: "#123456", creator: @author, updater: @author)
  end

  test "S9: prompt anônimo mostra Anônimo para quem não é o autor e o nome só para o autor" do
    prompt = create_prompt(anonymous: true)
    anonymous_label = I18n.t("prompts.card.footer.author_anonymous")

    assert_equal anonymous_label, prompt_author_label(prompt, @viewer)
    assert_equal anonymous_label, prompt_author_label(prompt, nil)
    assert_equal @author.name, prompt_author_label(prompt, @author)
  end

  test "prompt assinado mostra o nome do autor para todos" do
    assert_equal @author.name, prompt_author_label(create_prompt(anonymous: false), @viewer)
  end

  test "prompt novo, ainda sem autor: o nome de quem está criando" do
    assert_equal @viewer.name, prompt_author_label(Prompt.new, @viewer)
  end

  private

  def create_user(handle, name)
    User.create!(email: "helper-#{handle}@example.com", name: name, role: "user", password: "123456", password_confirmation: "123456")
  end

  def create_prompt(anonymous:)
    Prompt.create!(title: "Prompt helper", description: "Descricao", content: "Conteudo", category: @category,
                   visibility: "public", is_anonymous: anonymous, creator: @author, updater: @author)
  end
end
