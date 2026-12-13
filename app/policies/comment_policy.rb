# Os prompts que a pessoa pode comentar vêm do escopo Prompt.visible_to (nos controllers). O voto no próprio
# comentário é recusado pelo model (CommentVote), com mensagem própria.
# T34: o comentário removido (exclusão lógica) fica como está: ninguém edita, exclui de novo, fixa nem vota, e os votos
# que ele tinha ficam.
class CommentPolicy < ApplicationPolicy
  def create? = signed_in?
  def vote? = signed_in? && active?

  # Editar: só quem escreveu. Excluir: quem escreveu e a moderação (moderador e admin).
  def update? = active? && creator?
  def destroy? = active? && (creator? || admin? || moderator?)

  # Fixar (D4): só o autor do prompt, num comentário ativo do próprio prompt (o controller busca o comentário entre os
  # do prompt, e o model valida). Desafixar: o mesmo autor.
  def pin? = active? && prompt_author?
  def unpin? = prompt_author?

  private

  def active? = !record.deleted?
  def creator? = signed_in? && record.creator_id == user.id
  def prompt_author? = signed_in? && record.prompt.creator_id == user.id
end
