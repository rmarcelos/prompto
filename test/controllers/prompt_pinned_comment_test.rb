require "test_helper"

# T17 (S8): o formulário do prompt não fixa comentário (o recurso volta na T34, com endpoint próprio).
# Também cobre a exclusão de um prompt com comentário fixado, que dava 500 (FK pinned_comment_id).
class PromptPinnedCommentTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze

  test "S8: não é possível fixar comentário de outro prompt via params" do
    author = create_user("autor")
    other_author = create_user("outro-autor")
    prompt = create_prompt(author)
    foreign_comment = create_comment(create_prompt(other_author), author)
    sign_in author

    patch prompt_path(prompt), params: { prompt: prompt_form(prompt).merge(pinned_comment_id: foreign_comment.id) }

    assert_redirected_to prompt_path(prompt)
    assert_nil prompt.reload.pinned_comment_id
  end

  test "S8: criar prompt ignora pinned_comment_id" do
    author = create_user("autor")
    foreign_comment = create_comment(create_prompt(create_user("outro-autor")), author)
    form = prompt_form(create_prompt(author)).merge(title: "Prompt novo", pinned_comment_id: foreign_comment.id)
    sign_in author

    assert_difference("Prompt.count", 1) do
      post prompts_path, params: { prompt: form }
    end

    assert_nil Prompt.find_by!(title: "Prompt novo").pinned_comment_id
  end

  test "S8: prompt com fixado de outro prompt (gravado antes da correção) continua editável" do
    author = create_user("autor")
    prompt = create_prompt(author)
    foreign_comment = create_comment(create_prompt(create_user("outro-autor")), author)
    prompt.update_columns(pinned_comment_id: foreign_comment.id)
    sign_in author

    patch prompt_path(prompt), params: { prompt: prompt_form(prompt).merge(title: "Título editado") }

    assert_redirected_to prompt_path(prompt)
    assert_equal "Título editado", prompt.reload.title
  end

  test "T12: excluir prompt com comentário fixado não dá erro" do
    author = create_user("autor")
    prompt = create_prompt(author)
    pinned = create_comment(prompt, create_user("comentarista"))
    other = create_comment(prompt, create_user("outro-comentarista"))
    prompt.update!(pinned_comment: pinned)
    sign_in author

    delete prompt_path(prompt)

    assert_redirected_to prompts_path
    assert_equal I18n.t("prompts.flashes.destroy.success"), flash[:success]
    assert_not Prompt.exists?(prompt.id)
    assert_not Comment.exists?(id: [ pinned.id, other.id ])
  end

  private

  def create_user(label)
    User.create!(email: "pinned-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Pinned #{label}",
                 role: "user", password: PASSWORD, password_confirmation: PASSWORD)
  end

  def create_prompt(creator)
    category = Category.create!(name: "Categoria fixar #{SecureRandom.hex(4)}", color: "#123456", creator: creator, updater: creator)
    Prompt.create!(title: "Prompt fixar #{SecureRandom.hex(4)}", description: "Descricao", content: "Conteudo", category: category,
                   visibility: "public", is_anonymous: false, creator: creator, updater: creator)
  end

  def create_comment(prompt, creator)
    Comment.create!(prompt: prompt, content: "Comentário de #{creator.name}", creator: creator, updater: creator)
  end

  def prompt_form(prompt)
    { title: prompt.title, description: prompt.description, content: prompt.content, category_id: prompt.category_id,
      is_anonymous: prompt.is_anonymous, visibility: prompt.visibility, team_ids: [] }
  end
end
