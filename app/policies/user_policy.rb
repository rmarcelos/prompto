class UserPolicy < ApplicationPolicy
  def index? = signed_in?
  def show? = signed_in?
  def create? = admin?
  def update? = admin? || owner?
  def team_memberships? = update?
  def destroy? = signed_in?

  # Avatar: só o dono do perfil.
  def avatar? = owner?
  def destroy_avatar? = avatar?

  # Campo "papel" no formulário de usuário.
  def change_role? = admin?

  # No perfil: abas de favoritos e comentados, e os prompts que só o dono enxerga.
  def view_activity? = admin? || owner?

  private

  def owner? = signed_in? && user == record
end
