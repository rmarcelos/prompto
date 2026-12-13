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

  # Registrar o uso ao copiar o texto (T33): qualquer logado, menos o autor. O uso do próprio prompt não conta no
  # "usos" do perfil nem no ranking "mais usados". Como em favorite?, a visibilidade vem do escopo Prompt.visible_to,
  # no controller (UsagesController#set_prompt).
  def use? = signed_in? && !author?

  # S9: o nome de quem escreveu um prompt anônimo só vai para o próprio autor. Admin e moderador veem
  # como qualquer pessoa (a moderação não precisa do nome). O rótulo nas telas vem de
  # PromptAuthorHelper#prompt_author_label.
  def see_author? = !record.is_anonymous? || author?

  private

  def author? = signed_in? && record.creator_id == user.id
end
