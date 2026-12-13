require "test_helper"

# T16 (S9): prompt anônimo não revela quem o escreveu. O nome real do autor só vai para ele mesmo:
# nem no HTML, nem em atributos data-, nem no ranking, nem no perfil público dele. Admin e moderador
# veem como qualquer pessoa. E nenhuma tela mostra o "@handle" tirado do e-mail (D6: não expor e-mails).
class PromptAnonymityTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @author = create_user("user", "autora-sigilosa-#{token}", "Autora Sigilosa #{token}")
    @reader = create_user("user", "leitor-#{token}", "Leitor #{token}")
    @anonymous_category = create_category("Categoria do anônimo #{token}")
    @anonymous_prompt = create_prompt("Prompt anônimo S9 #{token}", @anonymous_category, anonymous: true)
  end

  test "S9: visitante não recebe o nome do autor de prompt anônimo" do
    # Curtido nesta semana: entraria no ranking padrão da lista (semanal, mais curtidos).
    Favorite.create!(user: @reader, prompt: @anonymous_prompt)

    other_viewers.each do |label, viewer|
      sign_in viewer

      [ prompt_path(@anonymous_prompt), prompts_path ].each do |path|
        get path

        assert_response :success, "#{label} em #{path}"
        assert_includes response.body, @anonymous_prompt.title, "#{label} em #{path}"
        assert_not_includes response.body, @author.name, "#{label} recebeu o nome do autor em #{path}"
        assert_not_includes response.body, user_path(@author), "#{label} recebeu o link do perfil do autor em #{path}"
      end

      get prompt_path(@anonymous_prompt)
      assert_select "#prompt-form-app[data-author-name=?]", I18n.t("prompts.card.footer.author_anonymous")

      sign_out viewer
    end
  end

  test "S9: o autor continua recebendo o próprio nome no editor do prompt anônimo" do
    sign_in @author
    get prompt_path(@anonymous_prompt)

    assert_response :success
    assert_select "#prompt-form-app[data-author-name=?]", @author.name
    assert_select "#prompt-form-app[data-is-anonymous=?]", "true"
  end

  test "S9: o perfil de outra pessoa não lista os prompts anônimos dela" do
    signed_prompt = create_prompt("Prompt assinado S9", create_category("Categoria do assinado"), anonymous: false)
    Favorite.create!(user: @reader, prompt: @anonymous_prompt)

    other_viewers.each do |label, viewer|
      sign_in viewer
      get user_path(@author)

      assert_response :success, label
      assert_includes response.body, signed_prompt.title, label
      assert_not_includes response.body, @anonymous_prompt.title, "#{label} viu o prompt anônimo no perfil do autor"
      assert_not_includes response.body, @anonymous_category.name, "#{label} viu a categoria do prompt anônimo nos filtros"
      # Prompts, curtidas e usos: contar o anônimo também o revelaria.
      assert_equal %w[1 0 0], profile_stats, label

      sign_out viewer
    end
  end

  test "S9: o dono vê os próprios prompts anônimos no perfil" do
    signed_prompt = create_prompt("Prompt assinado S9", create_category("Categoria do assinado"), anonymous: false)
    Favorite.create!(user: @reader, prompt: @anonymous_prompt)

    sign_in @author
    get user_path(@author)

    assert_response :success
    assert_includes response.body, signed_prompt.title
    assert_includes response.body, @anonymous_prompt.title
    assert_equal %w[2 1 0], profile_stats
  end

  test "S9: a aba de comentários do perfil não revela o autor de prompt anônimo" do
    Comment.create!(prompt: @anonymous_prompt, content: "Comentário no anônimo", creator: @reader, updater: @reader)

    { "dono do perfil" => @reader, "admin" => create_user("admin", "admin-#{SecureRandom.hex(4)}", "Admin S9") }.each do |label, viewer|
      sign_in viewer
      get user_path(@reader, scope: "commented")

      assert_response :success, label
      assert_includes response.body, "Comentário no anônimo", label
      assert_select ".profile-comment-context strong", text: I18n.t("prompts.card.footer.author_anonymous")
      assert_not_includes response.body, @author.name, label
      assert_not_includes response.body, email_handle(@author), label

      sign_out viewer
    end
  end

  # T16: o autor que comenta no próprio prompt anônimo aparece como "Autor do prompt" para quem não vê o autor
  # (PromptPolicy#see_author?), na página e no HTML que o JSON devolve. Ele mesmo continua vendo o próprio nome.
  test "T16: o comentário do autor no próprio prompt anônimo não revela o nome" do
    Comment.create!(prompt: @anonymous_prompt, content: "Nota da autora", creator: @author, updater: @author)
    prompt_author_label = I18n.t("prompts.comment.prompt_author")

    other_viewers.each do |label, viewer|
      sign_in viewer

      get prompt_path(@anonymous_prompt)
      assert_response :success, label
      assert_includes response.body, "Nota da autora", label
      assert_not_includes response.body, @author.name, "#{label} recebeu o nome do autor no comentário"
      assert_select ".comment-item .fw-semibold", text: prompt_author_label

      post prompt_comments_path(@anonymous_prompt), params: { comment: { content: "Resposta de #{label}" } }, as: :json
      section_html = response.parsed_body["comments_section_html"]
      assert_includes section_html, prompt_author_label, label
      assert_not_includes section_html, @author.name, "#{label} recebeu o nome do autor no JSON"

      sign_out viewer
    end

    sign_in @author
    get prompt_path(@anonymous_prompt)
    assert_select ".comment-item .fw-semibold", text: @author.name
  end

  # T16: no perfil do autor, a aba de comentários (só o dono e o admin a veem) não lista o comentário dele no próprio
  # prompt anônimo para o admin: o texto, igual ao da página do prompt, ligaria o nome ao prompt.
  test "T16: a aba de comentários do perfil não mostra o comentário do autor no próprio prompt anônimo" do
    Comment.create!(prompt: @anonymous_prompt, content: "Nota da autora", creator: @author, updater: @author)
    signed_prompt = create_prompt("Prompt assinado #{SecureRandom.hex(4)}", create_category("Categoria assinada #{SecureRandom.hex(4)}"), anonymous: false)
    Comment.create!(prompt: signed_prompt, content: "Nota no assinado", creator: @author, updater: @author)

    sign_in create_user("admin", "admin-#{SecureRandom.hex(4)}", "Admin T16")
    get user_path(@author, scope: "commented")

    assert_response :success
    assert_includes response.body, "Nota no assinado"
    assert_not_includes response.body, "Nota da autora"
    assert_not_includes response.body, @anonymous_category.name

    sign_in @author
    get user_path(@author, scope: "commented")

    assert_includes response.body, "Nota da autora"
    assert_includes response.body, "Nota no assinado"
  end

  test "D6: o perfil não mostra o @handle tirado do e-mail" do
    { "outra pessoa" => @reader, "o próprio dono" => @author }.each do |label, viewer|
      sign_in viewer
      get user_path(@author)

      assert_response :success, label
      assert_includes response.body, @author.name, label
      assert_not_includes response.body, email_handle(@author), "#{label} viu o @handle do e-mail"

      sign_out viewer
    end
  end

  private

  def other_viewers
    token = SecureRandom.hex(4)

    {
      "comum" => @reader,
      "moderador" => create_user("moderator", "moderador-#{token}", "Moderador S9"),
      "admin" => create_user("admin", "admin-#{token}", "Admin S9")
    }
  end

  def profile_stats = css_select(".profile-stat strong").map { |node| node.text.strip }

  def email_handle(user) = "@#{user.email.split('@').first}"

  def create_user(role, handle, name)
    User.create!(email: "#{handle}@empresa.example", name: name, role: role, password: "123456", password_confirmation: "123456")
  end

  def create_category(name)
    Category.create!(name: name, color: "#123456", creator: @author, updater: @author)
  end

  def create_prompt(title, category, anonymous:)
    Prompt.create!(title: title, description: "Descricao", content: "Conteudo", category: category, visibility: "public",
                   is_anonymous: anonymous, creator: @author, updater: @author)
  end
end
