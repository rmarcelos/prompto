class TeamPolicy < ApplicationPolicy
  # D6: /teams é aberto a qualquer logado, e qualquer logado cria uma equipe (vira o gestor dela).
  def index? = signed_in?
  def show? = signed_in?
  def create? = signed_in?

  # Gestor da equipe: admin ou quem tem is_group_mod nela. O papel global "moderator" não conta.
  # Guardado na instância: várias regras dependem dele e a consulta é a mesma.
  def manage?
    return @manage if defined?(@manage)

    @manage = admin? || (signed_in? && record.team_users.exists?(user_id: user.id, is_group_mod: true))
  end

  def update? = manage?
  def destroy? = manage?
  def manage_members? = manage?

  # S11: os e-mails dos membros só aparecem para quem gerencia a equipe.
  def view_member_emails? = manage?
end
