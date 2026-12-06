# Base das políticas: tudo é negado até a política do recurso liberar.
# new? e edit? seguem create? e update?, como as ações do Rails.
class ApplicationPolicy
  attr_reader :user, :record

  def initialize(user, record)
    @user = user
    @record = record
  end

  def index? = false
  def show? = false
  def create? = false
  def new? = create?
  def update? = false
  def edit? = update?
  def destroy? = false

  private

  def signed_in? = user.present?
  def admin? = signed_in? && user.admin?
  def moderator? = signed_in? && user.moderator?
end
