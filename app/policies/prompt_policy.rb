class PromptPolicy < ApplicationPolicy
  def index? = signed_in?
  def create? = signed_in?

  # Ver um prompt: a regra de visibilidade é uma só, o escopo Prompt.visible_to (público, autor, membros
  # das equipes do prompt; admin vê todos). Os controllers já buscam o prompt por esse escopo.
  def show? = signed_in? && Prompt.visible_to(user).exists?(record.id)

  def update? = author?
  def destroy? = author? || destroy_any?

  # Admin e moderador excluem o prompt de qualquer pessoa, inclusive os que não enxergam.
  def destroy_any? = admin? || moderator?

  # Favoritar: qualquer logado, menos o autor.
  def favorite? = signed_in? && !author?

  private

  def author? = signed_in? && record.creator_id == user.id
end
