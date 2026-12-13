class PromptTeamsController < ApplicationController
  before_action :require_user
  before_action :set_prompt
  before_action :set_prompt_team
  before_action -> { authorize! @prompt_team }

  def destroy
    if @prompt.visibility == 'team' && @prompt.prompt_teams.count <= 1
      flash[:error] = t('prompts.team_shares.flashes.destroy.last_team_forbidden')
      redirect_to prompt_path(@prompt), status: :see_other
      return
    end

    @prompt_team.destroy
    flash[:success] = t('prompts.team_shares.flashes.destroy.success')
    redirect_to prompt_path(@prompt), status: :see_other
  end

  private

  def set_prompt
    @prompt = Prompt.visible_to(current_user).find_by_param!(params[:prompt_id])
  end

  def set_prompt_team
    team = Team.find_by_param!(params[:team_id])
    @prompt_team = @prompt.prompt_teams.includes(:team).find_by!(team_id: team.id)
  end

  def forbidden_redirect
    redirect_to prompt_path(@prompt), status: :see_other, flash: { error: t("prompts.team_shares.flashes.destroy.forbidden") }
  end
end