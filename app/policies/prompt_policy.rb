# Ver um prompt não passa por aqui: a visibilidade é o escopo Prompt.visible_to.
class PromptPolicy < ApplicationPolicy
  def update? = author?
  def destroy? = author? || destroy_any?

  # Admin e moderador excluem o prompt de qualquer pessoa, inclusive os que não enxergam.
  def destroy_any? = admin? || moderator?

  # Favoritar: qualquer logado, menos o autor.
  def favorite? = signed_in? && !author?

  private

  def author? = signed_in? && record.creator_id == user.id
end
