class TeamPolicy < ApplicationPolicy
  # Gestor da equipe: admin ou quem tem is_group_mod nela. O papel global "moderator" não conta.
  def manage?
    admin? || (signed_in? && record.team_users.exists?(user_id: user.id, is_group_mod: true))
  end

  def update? = manage?
  def destroy? = manage?
  def manage_members? = manage?
end
