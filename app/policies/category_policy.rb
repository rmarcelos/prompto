# D3: qualquer logado cria pelo editor; admin e moderador gerenciam na página de gestão
# (listar, renomear, mesclar e excluir).
class CategoryPolicy < ApplicationPolicy
  def create? = signed_in?
  def index? = manage?
  def update? = manage?
  def destroy? = manage?
  def merge? = manage?

  private

  def manage? = admin? || moderator?
end
