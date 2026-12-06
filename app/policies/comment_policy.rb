# Os prompts que a pessoa pode comentar vêm do escopo Prompt.visible_to. O voto no próprio
# comentário é recusado pelo model (CommentVote), com mensagem própria.
class CommentPolicy < ApplicationPolicy
  def create? = signed_in?
  def vote? = signed_in?
end
