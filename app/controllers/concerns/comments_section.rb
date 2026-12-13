# A seção de comentários da página do prompt (prompts/_comments_section): a lista, o comentário ativo de quem vê (que
# trava o formulário de comentar) e o comentário novo do formulário. A página do prompt monta a seção ao abrir; as ações
# de comentário e de voto devolvem a seção nova por JSON (comments_section_html), que o JS troca na página.
module CommentsSection
  extend ActiveSupport::Concern

  private

  # T34: o fixado vai para o topo, e os outros seguem Comment.most_voted_first (os removidos no fim). A lista não é
  # paginada. O autor e os votos vêm junto, e o prompt de cada comentário é o próprio @prompt (associação inversa):
  # a política e o rótulo do autor não consultam o banco por comentário.
  def load_comments_section(prompt, new_comment: nil)
    comments = prompt.comments.includes(:creator, :comment_votes).most_voted_first.to_a
    pinned = comments.find { |comment| comment.id == prompt.pinned_comment_id }
    @comments = pinned ? [ pinned, *comments.excluding(pinned) ] : comments
    @existing_comment = @comments.find { |comment| comment.creator_id == current_user&.id && !comment.deleted? }
    @new_comment = new_comment || Comment.new(prompt: prompt)
  end

  def render_comments_section(message, message_type:, status: :ok)
    render json: {
      comments_section_html: render_to_string(partial: "prompts/comments_section", formats: [ :html ]),
      message: message,
      message_type: message_type
    }, status: status
  end
end
