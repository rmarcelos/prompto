# T36 (D2): a própria pessoa entra e sai de uma equipe pela página dela. Entra sempre como membro (nenhum parâmetro do
# pedido é lido): o cargo de moderador é dado por quem gerencia a equipe (TeamUsersController). O criador não sai (T1B).
class TeamMembershipsController < ApplicationController
  before_action :require_user
  before_action :set_team
  before_action -> { authorize! @team, :join? }, only: :create
  before_action -> { authorize! @team, :leave? }, only: :destroy

  def create
    @team.join(current_user)

    redirect_to team_path(@team), status: :see_other, flash: { success: t("teams.membership.flashes.create.success") }
  end

  def destroy
    @team.leave(current_user)

    redirect_to team_path(@team), status: :see_other, flash: { info: t("teams.membership.flashes.destroy.success") }
  end

  private

  def set_team
    @team = Team.find_by_param!(params[:team_id])
  end

  # join? só barra quem já participa, e leave?, o criador e quem não participa. Fora o criador, é um pedido repetido
  # (duplo clique, outra aba): a pessoa já está onde queria, e o aviso só confirma.
  def forbidden_redirect
    flash_message =
      if action_name == "create"
        { info: t("teams.membership.flashes.create.already_member") }
      elsif @team.created_by?(current_user)
        { error: t("teams.membership.flashes.destroy.creator_forbidden") }
      else
        { info: t("teams.membership.flashes.destroy.not_member") }
      end

    redirect_to team_path(@team), status: :see_other, flash: flash_message
  end
end
