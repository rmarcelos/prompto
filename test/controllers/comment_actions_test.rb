require "test_helper"

# T34 (D4): editar, excluir e fixar comentários. Quem escreveu edita e exclui o seu; moderador e admin excluem
# qualquer um. A exclusão é lógica: o texto vira "Comentário removido", e os votos ficam. O autor do prompt fixa um
# comentário do próprio prompt, que vai para o topo com um selo. A página usa o JSON (comments_section_html); pelo
# HTML, o sucesso volta para a seção (303) e a falha devolve a página do prompt com o erro (422).
class CommentActionsTest < ActionDispatch::IntegrationTest
  setup do
    @prompt_author = create_user("user", "autora")
    @commenter = create_user("user", "comentarista")
    @other = create_user("user", "outra")
    @moderator = create_user("moderator", "moderadora")
    @admin = create_user("admin", "admin")
    @category = Category.create!(name: "Categoria T34 #{SecureRandom.hex(4)}", color: "#123456", creator: @prompt_author, updater: @prompt_author)
    @prompt = create_prompt(@prompt_author)
    @comment = create_comment(@prompt, @commenter, "<p>Sugestão original</p>")
  end

  # ---------- editar ----------

  test "T34: quem escreveu edita o próprio comentário (JSON)" do
    sign_in @commenter

    patch prompt_comment_path(@prompt, @comment), params: { comment: { content: "<p>Sugestão revista</p>" } }, as: :json

    assert_response :success
    assert_equal "<p>Sugestão revista</p>", @comment.reload.content
    assert_equal @commenter, @comment.updater
    assert_equal I18n.t("comments.flashes.update.success"), response.parsed_body["message"]
    assert_equal "success", response.parsed_body["message_type"]
    assert_includes response.parsed_body["comments_section_html"], "Sugestão revista"
    assert_not_includes response.parsed_body["comments_section_html"], "Sugestão original"
  end

  test "T34: editar pelo HTML volta para a seção de comentários (303)" do
    sign_in @commenter

    patch prompt_comment_path(@prompt, @comment), params: { comment: { content: "<p>Pelo HTML</p>" } }

    assert_response :see_other
    assert_redirected_to prompt_path(@prompt, anchor: "comments-section")
    assert_equal I18n.t("comments.flashes.update.success"), flash[:success]
    assert_equal "<p>Pelo HTML</p>", @comment.reload.content
  end

  test "T34: ninguém edita o comentário de outra pessoa, nem o autor do prompt, o moderador ou o admin" do
    { "outra pessoa" => @other, "autor do prompt" => @prompt_author, "moderador" => @moderator, "admin" => @admin }.each do |label, user|
      sign_in user

      patch prompt_comment_path(@prompt, @comment), params: { comment: { content: "<p>Invasão</p>" } }, as: :json
      assert_response :forbidden, label

      patch prompt_comment_path(@prompt, @comment), params: { comment: { content: "<p>Invasão</p>" } }
      assert_response :redirect, label
      assert_equal I18n.t("flashes.forbidden"), flash[:error], label

      sign_out user
    end

    assert_equal "<p>Sugestão original</p>", @comment.reload.content
  end

  test "T34: editar com o texto vazio responde 422, no JSON e no HTML" do
    sign_in @commenter
    blank_message = Comment.new.errors.full_message(:content, I18n.t("errors.messages.blank"))

    patch prompt_comment_path(@prompt, @comment), params: { comment: { content: "" } }, as: :json

    assert_response :unprocessable_entity
    assert_equal blank_message, response.parsed_body["message"]
    assert_equal "error", response.parsed_body["message_type"]
    assert_includes response.parsed_body["comments_section_html"], "Sugestão original"

    patch prompt_comment_path(@prompt, @comment), params: { comment: { content: "" } }

    assert_response :unprocessable_entity
    assert_select "#prompt-form-app #comments-section"
    assert_select ".alert", text: /#{Regexp.escape(blank_message)}/

    # O que o editor manda quando a pessoa apaga todo o texto.
    patch prompt_comment_path(@prompt, @comment), params: { comment: { content: "<br>" } }, as: :json

    assert_response :unprocessable_entity
    assert_equal blank_message, response.parsed_body["message"]
    assert_equal "<p>Sugestão original</p>", @comment.reload.content
  end

  # ---------- excluir ----------

  test "T34: quem escreveu exclui o próprio comentário; a exclusão é lógica e os votos ficam" do
    CommentVote.create!(comment: @comment, user: @other, value: 1)
    CommentVote.create!(comment: @comment, user: @prompt_author, value: 1)
    sign_in @commenter

    assert_no_difference([ "Comment.count", "CommentVote.count" ]) do
      delete prompt_comment_path(@prompt, @comment), as: :json
    end

    assert_response :success
    assert_equal I18n.t("comments.flashes.destroy.success"), response.parsed_body["message"]
    @comment.reload
    assert @comment.deleted?
    assert_equal 2, @comment.votes_score

    section = Nokogiri::HTML5.fragment(response.parsed_body["comments_section_html"])
    item = section.at_css("[data-comment-id='#{@comment.id}']")
    assert item, "o comentário removido continua na lista"
    assert_includes item.text, I18n.t("prompts.comment.removed")
    assert_not_includes item.text, "Sugestão original"
    assert_not_includes item.text, @commenter.name
    assert_equal "2", item.at_css(".comment-score").text.strip
    assert_includes section.text, I18n.t("prompts.comments_section.title", count: 0)
  end

  test "T34: excluir pelo HTML responde 303 e volta para a seção" do
    sign_in @commenter

    delete prompt_comment_path(@prompt, @comment)

    assert_response :see_other
    assert_redirected_to prompt_path(@prompt, anchor: "comments-section")
    assert_equal I18n.t("comments.flashes.destroy.success"), flash[:success]
    assert @comment.reload.deleted?
  end

  test "T34: moderador e admin excluem o comentário de qualquer pessoa" do
    { "moderador" => @moderator, "admin" => @admin }.each do |label, user|
      comment = create_comment(@prompt, create_user("user", "alvo-#{label}"), "<p>Alvo #{label}</p>")
      sign_in user

      delete prompt_comment_path(@prompt, comment), as: :json

      assert_response :success, label
      assert comment.reload.deleted?, label
      assert_equal user, comment.updater, label
      sign_out user
    end
  end

  test "T34: comum não exclui o comentário de outra pessoa, nem o autor do prompt, e não vê o botão" do
    { "outra pessoa" => @other, "autor do prompt" => @prompt_author }.each do |label, user|
      sign_in user

      get prompt_path(@prompt)
      assert_select "#delete-comment-#{@comment.id}", 0, label

      delete prompt_comment_path(@prompt, @comment), as: :json
      assert_response :forbidden, label

      delete prompt_comment_path(@prompt, @comment)
      assert_response :redirect, label
      assert_equal I18n.t("flashes.forbidden"), flash[:error], label

      sign_out user
    end

    assert_not @comment.reload.deleted?

    sign_in @moderator
    get prompt_path(@prompt)
    assert_select "#delete-comment-#{@comment.id}", 1
  end

  test "T34: o comentário de um prompt que a pessoa não vê dá 404, como o resto da seção" do
    private_prompt = create_prompt(@prompt_author, visibility: "private")
    comment = create_comment(private_prompt, @prompt_author, "<p>No privado</p>")
    sign_in @moderator

    delete prompt_comment_path(private_prompt, comment), as: :json
    assert_response :not_found

    delete prompt_comment_path(private_prompt, comment)
    assert_redirected_to root_path
    assert_equal I18n.t("flashes.record_not_found"), flash[:error]
    assert_not comment.reload.deleted?

    sign_out @moderator
    sign_in @admin
    delete prompt_comment_path(private_prompt, comment), as: :json
    assert_response :success
    assert comment.reload.deleted?
  end

  test "T34: o comentário removido não entra no total da seção e vai para o fim da lista" do
    voters = 2.times.map { |index| create_user("user", "eleitor-#{index}") }
    removed = create_comment(@prompt, @other, "<p>Muito votado</p>")
    voters.each { |voter| CommentVote.create!(comment: removed, user: voter, value: 1) }
    removed.remove!(by: @other)
    sign_in @prompt_author

    get prompt_path(@prompt)

    assert_response :success
    assert_select "#comments-section h6", text: I18n.t("prompts.comments_section.title", count: 1)
    ids = css_select(".comment-item").map { |item| item["data-comment-id"].to_i }
    assert_equal [ @comment.id, removed.id ], ids
  end

  # ---------- comentar de novo ----------

  test "T34: quem removeu o próprio comentário pode comentar de novo" do
    sign_in @commenter
    delete prompt_comment_path(@prompt, @comment), as: :json

    get prompt_path(@prompt)
    assert_select "form[action='#{prompt_comments_path(@prompt)}']", 1

    assert_difference("Comment.count", 1) do
      post prompt_comments_path(@prompt), params: { comment: { content: "<p>Segunda chance</p>" } }, as: :json
    end

    assert_response :success
    assert_equal 1, Comment.active.where(prompt: @prompt, creator: @commenter).count
    assert_includes response.parsed_body["comments_section_html"], "Segunda chance"
    assert_includes response.parsed_body["comments_section_html"], I18n.t("prompts.comments_section.single_comment_title")
  end

  test "T34: com um comentário ativo, o segundo é recusado com 422, no JSON e no HTML" do
    sign_in @commenter
    taken = I18n.t("activerecord.errors.models.comment.attributes.creator_id.taken")

    assert_no_difference("Comment.count") do
      post prompt_comments_path(@prompt), params: { comment: { content: "<p>Outro</p>" } }, as: :json
      assert_response :unprocessable_entity
      assert_equal taken, response.parsed_body["message"]

      post prompt_comments_path(@prompt), params: { comment: { content: "<p>Outro</p>" } }
      assert_response :unprocessable_entity
      assert_select ".alert", text: /#{Regexp.escape(taken)}/
      assert_select "#prompt-form-app #comments-section"
    end
  end

  # T1C: dois envios juntos passam pela validação, e o índice único recusa o segundo INSERT. Antes, 500.
  test "T1C: envio duplo de comentário não dá 500: o segundo recebe a mensagem da validação (422)" do
    sign_in @other
    taken = I18n.t("activerecord.errors.models.comment.attributes.creator_id.taken")
    create_comment(@prompt, @other, "<p>Primeiro envio</p>")

    skipping_uniqueness_validation do
      assert_no_difference("Comment.count") do
        post prompt_comments_path(@prompt), params: { comment: { content: "<p>Segundo envio</p>" } }, as: :json
        assert_response :unprocessable_entity
        assert_equal taken, response.parsed_body["message"]
        assert_includes response.parsed_body["comments_section_html"], "Primeiro envio"

        post prompt_comments_path(@prompt), params: { comment: { content: "<p>Segundo envio</p>" } }
        assert_response :unprocessable_entity
        assert_select ".alert", text: /#{Regexp.escape(taken)}/
      end
    end
  end

  test "T34: comentário vazio pelo HTML devolve a página do prompt com o erro (422)" do
    sign_in @other

    assert_no_difference("Comment.count") do
      post prompt_comments_path(@prompt), params: { comment: { content: "" } }
    end

    assert_response :unprocessable_entity
    assert_select "#prompt-form-app #comments-section"
    assert_select ".alert", text: /#{Regexp.escape(Comment.new.errors.full_message(:content, I18n.t("errors.messages.blank")))}/
  end

  # ---------- fixar ----------

  test "T34: o autor do prompt fixa um comentário, que vai para o topo com o selo" do
    voted = create_comment(@prompt, @other, "<p>Mais votado</p>")
    CommentVote.create!(comment: voted, user: @moderator, value: 1)
    @prompt.update_columns(updated_at: 2.days.ago)
    updated_at = @prompt.reload.updated_at
    sign_in @prompt_author

    patch pin_prompt_comment_path(@prompt, @comment), as: :json

    assert_response :success
    assert_equal I18n.t("comments.flashes.pin.success"), response.parsed_body["message"]
    assert_equal @comment.id, @prompt.reload.pinned_comment_id
    assert_equal updated_at, @prompt.updated_at

    section = Nokogiri::HTML5.fragment(response.parsed_body["comments_section_html"])
    items = section.css(".comment-item")
    assert_equal [ @comment.id, voted.id ], items.map { |item| item["data-comment-id"].to_i }
    assert items.first.at_css(".comment-pinned-badge"), "o fixado tem o selo"
    assert_nil items.last.at_css(".comment-pinned-badge")
  end

  test "T34: fixar outro troca o fixado, e desafixar solta (JSON e HTML)" do
    other_comment = create_comment(@prompt, @other, "<p>Outro</p>")
    @prompt.update!(pinned_comment: @comment)
    sign_in @prompt_author

    patch pin_prompt_comment_path(@prompt, other_comment)
    assert_response :see_other
    assert_redirected_to prompt_path(@prompt, anchor: "comments-section")
    assert_equal other_comment.id, @prompt.reload.pinned_comment_id

    delete pin_prompt_comment_path(@prompt, other_comment), as: :json
    assert_response :success
    assert_equal I18n.t("comments.flashes.unpin.success"), response.parsed_body["message"]
    assert_nil @prompt.reload.pinned_comment_id
    assert_nil Nokogiri::HTML5.fragment(response.parsed_body["comments_section_html"]).at_css(".comment-pinned-badge")
  end

  test "T34: só o autor do prompt fixa e desafixa, e só ele vê os botões" do
    pinned = create_comment(@prompt, @other, "<p>Fixado</p>")
    @prompt.update!(pinned_comment: pinned)

    { "quem comentou" => @commenter, "outra pessoa" => @other, "moderador" => @moderator, "admin" => @admin }.each do |label, user|
      sign_in user

      get prompt_path(@prompt)
      assert_select "form[action='#{pin_prompt_comment_path(@prompt, @comment)}']", 0, label

      patch pin_prompt_comment_path(@prompt, @comment), as: :json
      assert_response :forbidden, label
      delete pin_prompt_comment_path(@prompt, pinned), as: :json
      assert_response :forbidden, label

      sign_out user
    end

    assert_equal pinned.id, @prompt.reload.pinned_comment_id

    sign_in @prompt_author
    get prompt_path(@prompt)
    assert_select "form[action='#{pin_prompt_comment_path(@prompt, @comment)}']", 1
    assert_select "form[action='#{pin_prompt_comment_path(@prompt, pinned)}']", 1
  end

  test "T34: fixar comentário de outro prompt é recusado" do
    other_prompt = create_prompt(@prompt_author)
    foreign_comment = create_comment(other_prompt, @other, "<p>De outro prompt</p>")
    sign_in @prompt_author

    patch pin_prompt_comment_path(@prompt, foreign_comment), as: :json
    assert_response :not_found

    patch pin_prompt_comment_path(@prompt, foreign_comment)
    assert_redirected_to root_path

    assert_nil @prompt.reload.pinned_comment_id
    assert_nil other_prompt.reload.pinned_comment_id
  end

  test "T34: o comentário fixado deixa de ser o fixado ao ser removido, e o removido não é fixado" do
    @prompt.update!(pinned_comment: @comment)
    sign_in @commenter
    delete prompt_comment_path(@prompt, @comment), as: :json
    assert_nil @prompt.reload.pinned_comment_id
    sign_out @commenter

    sign_in @prompt_author
    patch pin_prompt_comment_path(@prompt, @comment), as: :json

    assert_response :forbidden
    assert_nil @prompt.reload.pinned_comment_id
  end

  # ---------- botões e consultas ----------

  test "T34: o botão de editar só aparece para quem escreveu, e o comentário removido não tem ações" do
    sign_in @commenter
    get prompt_path(@prompt)
    assert_select "[data-comment-id='#{@comment.id}'] [data-comment-edit-toggle]", minimum: 1
    assert_select "#edit-comment-#{@comment.id} form[action='#{prompt_comment_path(@prompt, @comment)}']", 1
    sign_out @commenter

    sign_in @moderator
    get prompt_path(@prompt)
    assert_select "[data-comment-id='#{@comment.id}'] [data-comment-edit-toggle]", 0
    assert_select "#edit-comment-#{@comment.id}", 0

    @comment.remove!(by: @moderator)
    get prompt_path(@prompt)
    assert_select "[data-comment-id='#{@comment.id}'] form", 0
    assert_select "[data-comment-id='#{@comment.id}'] button:not([disabled])", 0
  end

  test "T34: a seção de comentários não faz uma consulta por comentário" do
    sign_in @moderator
    get prompt_path(@prompt)
    few = queries_count { get prompt_path(@prompt) }

    4.times do |index|
      comment = create_comment(@prompt, create_user("user", "mais-#{index}"), "<p>Mais #{index}</p>")
      CommentVote.create!(comment: comment, user: @other, value: 1)
    end
    @prompt.comments.last.remove!(by: @moderator)
    @prompt.update!(pinned_comment: @prompt.comments.first)
    many = queries_count { get prompt_path(@prompt) }

    assert_response :success
    assert_select ".comment-item", 5
    assert_equal few, many
  end

  private

  def create_user(role, label)
    User.create!(email: "t34-#{label}-#{SecureRandom.hex(4)}@example.com", name: "T34 #{label.capitalize}", role: role,
                 password: "123456", password_confirmation: "123456")
  end

  def create_prompt(author, visibility: "public")
    Prompt.create!(title: "Prompt T34", description: "Descricao", content: "Conteudo", category: @category,
                   visibility: visibility, is_anonymous: false, creator: author, updater: author)
  end

  def create_comment(prompt, creator, content)
    Comment.create!(prompt: prompt, content: content, creator: creator, updater: creator)
  end

  # A corrida de dois envios: a validação de cada um não acha o outro, e o índice único recusa o segundo INSERT.
  def skipping_uniqueness_validation
    validator = Comment.validators_on(:creator_id).grep(ActiveRecord::Validations::UniquenessValidator).first
    validator.define_singleton_method(:validate_each) { |*| }
    yield
  ensure
    validator.singleton_class.remove_method(:validate_each)
  end
end
