class TeamPolicy < ApplicationPolicy
  # D6: /teams é aberto a qualquer logado, e qualquer logado cria uma equipe (vira o gestor dela).
  def index? = signed_in?
  def show? = signed_in?
  def create? = signed_in?

  # Gestor da equipe: admin ou quem tem is_group_mod nela. O papel global "moderator" não conta.
  def manage? = admin? || membership&.is_group_mod == true

  def update? = manage?
  def destroy? = manage?
  def manage_members? = manage?

  # S11: os e-mails dos membros só aparecem para quem gerencia a equipe.
  def view_member_emails? = manage?

  # T36 (D2): quem não participa entra na equipe pela página dela (sempre como membro, Team#join); quem participa sai,
  # menos o criador, que é sempre moderador (T1B). Vale também para o admin: gerenciar não depende de participar.
  def join? = signed_in? && membership.nil?
  def leave? = membership.present? && !record.created_by?(user)

  private

  # O vínculo de quem pede com a equipe. Guardado na instância: várias regras dependem dele e a consulta é a mesma.
  def membership
    return @membership if defined?(@membership)

    @membership = signed_in? ? record.team_users.find_by(user_id: user.id) : nil
  end
end
