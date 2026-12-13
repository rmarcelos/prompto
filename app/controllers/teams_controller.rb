class TeamsController < ApplicationController
  TEAMS_INDEX_PER_PAGE = 10

  before_action :require_user
  before_action :set_team, only: [:show, :edit, :update, :destroy]
  before_action -> { authorize!(@team || Team) }
  before_action :set_team_context, only: [:show, :update]

  def index
    team_scope = Team.includes(team_users: :user, prompt_teams: :prompt).order(:name)
    @teams, @teams_pagination = paginate_scope(team_scope, per_page: TEAMS_INDEX_PER_PAGE)
  end

  def show
  end

  def new
    @team = Team.new
  end

  def create
    @team = Team.new(team_params)
    @team.creator = current_user
    @team.updater = current_user

    Team.transaction do
      @team.save!
      membership = @team.team_users.find_or_initialize_by(user: current_user)
      membership.is_group_mod = true
      membership.save!
    end

    flash[:success] = t('teams.flashes.create.success')
    redirect_to @team
  rescue ActiveRecord::RecordInvalid
    render :new, status: :unprocessable_entity
  end

  def edit
    redirect_to team_path(@team, anchor: "team-name-form")
  end

  def update
    @team.updater = current_user

    if @team.update(team_params)
      flash[:success] = t('teams.flashes.update.success')
      redirect_to @team
    else
      render :show, status: :unprocessable_entity
    end
  end

  def destroy
    @team.destroy

    flash[:success] = t('teams.flashes.destroy.success')
    redirect_to teams_path
  end

  private

  def set_team
    @team = Team.find_by_param!(params[:id])
  end

  def team_params
    params.require(:team).permit(:name)
  end

  # Editar e excluir voltam para a equipe. Listar, ver e criar: o padrão (voltar para a própria equipe
  # negada seria um laço).
  def forbidden_redirect
    return super unless action_name.in?(%w[edit update destroy])

    redirect_to team_path(@team), flash: { error: t("teams.flashes.update.forbidden") }
  end

  def set_team_context
    @team_memberships = @team.team_users.includes(:user).joins(:user).order('users.name')
    @available_users = User.where.not(id: @team.user_ids).order(:name)
    team_policy = policy(@team)
    @can_manage_team = team_policy.manage?
    @can_view_member_emails = team_policy.view_member_emails?
    # T36: "Entrar no time" e "Sair do time", só para a própria pessoa.
    @can_join_team = team_policy.join?
    @can_leave_team = team_policy.leave?
  end
end