class UserPolicy < ApplicationPolicy
  # S2 (D6): a lista mostra o e-mail e o papel de todos, então é só para admin. O perfil é aberto.
  def index? = admin?
  def show? = signed_in?
  def create? = admin?
  def update? = admin? || owner?
  def team_memberships? = update?

  # Excluir: só admin, nunca a si mesmo, o usuário system (dono do conteúdo de contas excluídas)
  # ou o último admin.
  def destroy? = admin? && !owner? && !record.system_user? && !last_admin?

  # Avatar: só o dono do perfil.
  def avatar? = owner?
  def destroy_avatar? = avatar?

  # Campo "papel" no formulário de usuário.
  def change_role? = admin?

  # No perfil: abas de favoritos e comentados, e os prompts que só o dono enxerga.
  def view_activity? = admin? || owner?

  private

  def owner? = signed_in? && user == record
  def last_admin? = record.admin? && !User.admins.where.not(id: record.id).exists?
end
