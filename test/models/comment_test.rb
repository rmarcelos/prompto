require "test_helper"

# T34: a exclusão de comentário é lógica (deleted_at). O texto sai da tela, os votos ficam, e quem removeu o próprio
# comentário pode comentar de novo no mesmo prompt.
class CommentTest < ActiveSupport::TestCase
  setup do
    @author = create_user("autora")
    @commenter = create_user("comentarista")
    @moderator = create_user("moderadora", role: "moderator")
    category = Category.create!(name: "Categoria comentário #{SecureRandom.hex(4)}", color: "#123456", creator: @author, updater: @author)
    @prompt = Prompt.create!(title: "Prompt comentado", description: "Descricao", content: "Conteudo", category: category,
                             visibility: "public", is_anonymous: false, creator: @author, updater: @author)
    @comment = create_comment(@commenter, "Sugestão")
  end

  test "T34: remove! marca o comentário como removido, guarda quem removeu e mantém os votos" do
    CommentVote.create!(comment: @comment, user: @author, value: 1)
    CommentVote.create!(comment: @comment, user: @moderator, value: 1)

    @comment.remove!(by: @moderator)

    @comment.reload
    assert @comment.deleted?
    assert_equal @moderator, @comment.updater
    assert_equal 2, @comment.comment_votes.count
    assert_equal 2, @comment.votes_score
    assert_not_includes Comment.active, @comment
  end

  test "T34: remover o comentário fixado solta o fixado, no banco e no prompt carregado" do
    @prompt.update!(pinned_comment: @comment)
    comment = @prompt.comments.find(@comment.id)

    comment.remove!(by: @commenter)

    assert_nil @prompt.pinned_comment_id
    assert_nil @prompt.reload.pinned_comment_id
  end

  test "T34: remover um comentário que não é o fixado não mexe no fixado" do
    pinned = create_comment(@author, "Fixada")
    @prompt.update!(pinned_comment: pinned)

    @comment.remove!(by: @commenter)

    assert_equal pinned.id, @prompt.reload.pinned_comment_id
  end

  test "T34: um comentário ativo por pessoa em cada prompt; o removido não conta" do
    second = Comment.new(prompt: @prompt, content: "De novo", creator: @commenter, updater: @commenter)
    assert_not second.valid?
    assert second.errors.added?(:creator_id, :taken, value: @commenter.id)

    @comment.remove!(by: @commenter)

    assert second.valid?, second.errors.full_messages.to_sentence
    second.save!
    assert_equal 2, Comment.where(prompt: @prompt, creator: @commenter).count
    assert_equal [ second ], Comment.active.where(prompt: @prompt, creator: @commenter).to_a
  end

  test "T34: o banco recusa dois comentários ativos da mesma pessoa no prompt e aceita um ativo e um removido" do
    assert_raises(ActiveRecord::RecordNotUnique) do
      Comment.transaction(requires_new: true) do
        Comment.new(prompt: @prompt, content: "Ativo repetido", creator: @commenter, updater: @commenter).save!(validate: false)
      end
    end

    @comment.update_columns(deleted_at: Time.current)
    assert Comment.new(prompt: @prompt, content: "Novo ativo", creator: @commenter, updater: @commenter).save(validate: false)
  end

  # Quem apaga todo o texto no editor deixa marcação sem texto (<br>, <p><br></p>, &nbsp;). Antes, isso passava no
  # presence e gravava um comentário invisível, ao comentar e ao editar.
  test "T34: comentário só com marcação, sem texto, conta como vazio" do
    [ "<br>", "<p><br></p>", "<div>&nbsp;</div>", " <p> </p> " ].each do |content|
      @comment.content = content
      assert_not @comment.valid?, content
      assert_equal [ "não pode ficar em branco" ], @comment.errors[:content], content
    end

    @comment.content = ""
    @comment.valid?
    assert_equal [ "não pode ficar em branco" ], @comment.errors[:content], "vazio: uma mensagem só"

    @comment.content = "<p>ok</p>"
    assert @comment.valid?

    # Um invisível gravado antes da regra ainda pode ser removido.
    @comment.reload.update_column(:content, "<br>")
    @comment.remove!(by: @commenter)
    assert @comment.reload.deleted?
  end

  test "T34: na seção, os ativos vêm do mais votado ao menos, e os removidos vão para o fim" do
    voters = 3.times.map { |index| create_user("eleitor-#{index}") }
    top_removed = create_comment(create_user("removida"), "Mais votada, removida")
    voters.each { |voter| CommentVote.create!(comment: top_removed, user: voter, value: 1) }
    voted = create_comment(create_user("votada"), "Um voto")
    CommentVote.create!(comment: voted, user: voters.first, value: 1)
    top_removed.remove!(by: @moderator)

    assert_equal [ voted, @comment, top_removed ], @prompt.comments.most_voted_first.to_a
  end

  private

  def create_user(label, role: "user")
    User.create!(email: "comment-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Comentário #{label}", role: role,
                 password: "123456", password_confirmation: "123456")
  end

  def create_comment(creator, content)
    Comment.create!(prompt: @prompt, content: content, creator: creator, updater: creator)
  end
end
