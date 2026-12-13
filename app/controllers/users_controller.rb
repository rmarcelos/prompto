class UsersController < ApplicationController
  USERS_INDEX_PER_PAGE = 10
  PROFILE_LIST_PER_PAGE = 10

  # Calback DO CONTROLLER quer força o uso da função privada ":set_user", que espera um id.
  # Por isso index não deve ser listada aqui.

  before_action :require_user, only: [ :index, :show, :new, :create, :edit, :update, :destroy, :avatar, :destroy_avatar, :team_memberships ]
  before_action :set_user, only: [ :show, :edit, :update, :destroy, :avatar, :destroy_avatar, :team_memberships ]
  before_action -> { authorize!(@user || User) }, except: :home
  before_action :set_profile_activity_visibility, only: [ :show, :edit, :update ]
  before_action :set_profile_overview_stats, only: [ :show, :edit, :update ]
  before_action :set_team_membership_options, only: [ :edit, :update, :team_memberships ]

  def home
    return redirect_to user_path(current_user) if user_signed_in?

    render 'devise/sessions/new'
  end

  def index
    # 'User' no singular, pois a referência aqui é ao nome do model
    @users, @users_pagination = paginate_scope(User.order(:name), per_page: USERS_INDEX_PER_PAGE)
  end

  def show
    @prompt_scope = selected_prompt_scope
    @prompt_search_in = selected_prompt_search_in
    @prompt_query = params[:query].to_s.strip
    @prompt_category_id = params[:category_id].presence
    @favorite_return_to = request.fullpath
    @prompt_filter_categories = Category.joins(:prompts)
                                      .where(prompts: { id: related_prompt_ids_scope.select(:id) })
                                      .distinct
                                      .alphabetical
    # B17: só a lista da aba aberta é paginada, 10 por página como em /prompts. Os números do perfil
    # (set_profile_overview_stats) continuam sobre todos os prompts.
    if @prompt_scope == "commented"
      @visible_comments, @profile_list_pagination = paginate_scope(profile_comments_scope, per_page: PROFILE_LIST_PER_PAGE)
    else
      @visible_prompts, @profile_list_pagination = paginate_scope(profile_prompts_scope, per_page: PROFILE_LIST_PER_PAGE)
    end
  end

  def new
    # Para que a verificação de erros do formulário (shared/_form_errors, 'record.errors.any?') não quebre
    # na primeira vez que a página é carregada, precisamos instanciar um objeto
    # vazio na ação new no controller:

    @user = User.new
  end

  def create
    @user = User.new(user_params)

    if @user.save
      flash[:success] = t("users.flashes.create.success")

      # Automaticamente o rails manda o id do usuário criado pro show
      redirect_to @user
    else
      # 422: com 200 o Turbo descarta a resposta e o erro não aparece (B1).
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    @user.current_password_required = policy(@user).require_current_password?

    if @user.update(user_params)
      # Trocar a própria senha muda o hash que o Devise guarda na sessão: sem renovar, a pessoa sairia
      # na próxima página.
      bypass_sign_in(@user) if @user == current_user && @user.saved_change_to_encrypted_password?
      flash[:success] = t("users.flashes.update.success")
      redirect_to @user
    else
      # 422: com 200 o Turbo ignora a resposta e o erro (ex.: senha atual) não aparece.
      render :edit, status: :unprocessable_entity
    end
  end

  def team_memberships
    ActiveRecord::Base.transaction do
      Users::TeamMembershipSync.new(
        user: @user,
        teams: @available_teams,
        memberships: permitted_team_membership_params
      ).call
    end

    flash[:success] = t("users.flashes.team_memberships.success")
    redirect_to edit_user_path(@user)
  rescue ActiveRecord::RecordInvalid => e
    flash[:error] = e.record.errors.full_messages.to_sentence
    redirect_to edit_user_path(@user)
  end

  def avatar
    avatar_upload = params.dig(:user, :avatar_upload)

    if avatar_upload.blank?
      flash[:error] = t("users.flashes.avatar.missing_file")
      redirect_to user_path(@user) and return
    end

    if Users::AvatarUpload.new(user: @user, upload: avatar_upload).call
      flash[:success] = t("users.flashes.avatar.success")
    else
      flash[:error] = @user.errors.full_messages.to_sentence
    end

    redirect_to user_path(@user)
  end

  def destroy_avatar
    @user.avatar.purge if @user.avatar_attached?
    flash[:success] = t("users.flashes.avatar.destroy_success")
    redirect_to user_path(@user)
  end

  def destroy
    # Foi criado um link_to na lista de index.html.erb para ser fácil visualizar
    # o usuário a ser deletado.
    # Quem pode excluir já foi decidido no before_action (UserPolicy#destroy?); a senha do
    # próprio admin é só uma confirmação a mais.

    if params[:password].blank?
      flash[:warning] = t("users.flashes.destroy.password_required")
      redirect_to @user and return
    end

    unless current_user.valid_password?(params[:password])
      flash[:error] = t("users.flashes.destroy.invalid_password")
      redirect_to @user and return
    end

    Users::Deletion.new(user: @user).call
    flash[:success] = t("users.flashes.destroy.success")

    redirect_to users_path
  rescue Users::Deletion::NotAllowed
    # A política já passou, mas o serviço recusou (ex.: dois admins excluindo um ao outro ao mesmo tempo).
    forbidden_redirect
  end

  private

  def set_user
    @user = User.find_by_param!(params[:id])
  end

  def user_params
    # Não é necessário incluir updated_at e crated_at, pois o rails já lida com isso.
    # current_password só é conferida quando o update a exige (ver #update).
    permitted_attributes = [ :email, :name, :password, :password_confirmation, :current_password, :avatar_upload ]
    
    # adiciona um atributo a uma lista apenas quando uma condição for verdadeira.
    permitted_attributes << :role if policy(@user || User).change_role?

    attributes = params.require(:user).permit(permitted_attributes)

    if action_name == "update" && attributes[:password].blank?
      attributes.delete(:password)
      attributes.delete(:password_confirmation)
    end

    attributes
  end

  def set_profile_activity_visibility
    @can_view_profile_activity = policy(@user).view_activity?
  end

  def set_profile_overview_stats
    # T28: para quem não é dono nem admin, o escopo vem de `visible_to`, que tem `distinct`. Somar direto
    # nele vira SUM(DISTINCT ...) e junta prompts com o mesmo número; pelo id, cada prompt entra uma vez.
    created_prompts_scope = Prompt.where(id: profile_created_prompts_scope.select(:id))
    @created_prompts_count = created_prompts_scope.count
    @created_prompts_uses_count = created_prompts_scope.sum(:uses_count)
    @created_prompts_favorites_count = created_prompts_scope.sum(:favorites_count)
  end

  def prompt_card_scope(relation)
    relation.includes(:category, :tags, :creator, :favorites)
  end

  def comment_card_scope(relation)
    relation.includes(:comment_votes, prompt: [ :creator, :category ])
  end

  # O id desempata itens criados no mesmo instante: sem ele, a ordem entre páginas não é garantida e um
  # item pode repetir ou sumir.
  def profile_prompts_scope
    prompt_card_scope(apply_prompt_filters(active_prompt_scope)).recent.order(id: :desc)
  end

  def profile_comments_scope
    comment_card_scope(apply_comment_filters(commented_comments_scope)).order(created_at: :desc, id: :desc)
  end

  def active_prompt_scope
    case @prompt_scope
    when "favorited"
      favorited_prompts_scope
    else
      profile_created_prompts_scope
    end
  end

  def favorited_prompts_scope
    Prompt.joins(:favorites).where(favorites: { user_id: @user.id }).distinct
  end

  # Só os comentários ativos (T35, T34). T16: o comentário do dono do perfil no próprio prompt anônimo só aparece para
  # ele (view_anonymous_prompts?): para os outros, o texto, igual ao da página do prompt, ligaria o nome ao prompt.
  def commented_comments_scope
    comments = @user.created_comments.active
    return comments if policy(@user).view_anonymous_prompts?

    comments.where.not(prompt_id: @user.created_prompts.where(is_anonymous: true).select(:id))
  end

  def apply_comment_filters(relation)
    filtered_relation = relation.joins(:prompt)
    filtered_relation = filtered_relation.where(prompts: { category_id: @prompt_category_id }) if @prompt_category_id.present?
    return filtered_relation if @prompt_query.blank?

    query = "%#{ActiveRecord::Base.sanitize_sql_like(@prompt_query.downcase)}%"

    case @prompt_search_in
    when "title"
      filtered_relation.where("LOWER(prompts.title) LIKE ?", query)
    when "tags"
      filtered_relation.joins(prompt: :tags).where("LOWER(tags.name) LIKE ?", query).distinct
    when "content"
      filtered_relation.where("LOWER(comments.content) LIKE :query OR LOWER(prompts.content) LIKE :query", query: query)
    else
      filtered_relation.left_outer_joins(prompt: :tags)
                       .where("LOWER(comments.content) LIKE :query OR LOWER(prompts.title) LIKE :query OR LOWER(prompts.description) LIKE :query OR LOWER(prompts.content) LIKE :query OR LOWER(tags.name) LIKE :query", query: query)
                       .distinct
    end
  end

  def apply_prompt_filters(relation)
    filtered_relation = relation
    filtered_relation = filtered_relation.where(category_id: @prompt_category_id) if @prompt_category_id.present?
    return filtered_relation if @prompt_query.blank?

    query = "%#{ActiveRecord::Base.sanitize_sql_like(@prompt_query.downcase)}%"

    case @prompt_search_in
    when "title"
      filtered_relation.where("LOWER(prompts.title) LIKE ?", query)
    when "tags"
      filtered_relation.joins(:tags).where("LOWER(tags.name) LIKE ?", query).distinct
    when "content"
      filtered_relation.where("LOWER(prompts.content) LIKE ?", query)
    else
      filtered_relation.left_outer_joins(:tags)
                       .where("LOWER(prompts.title) LIKE :query OR LOWER(prompts.description) LIKE :query OR LOWER(prompts.content) LIKE :query OR LOWER(tags.name) LIKE :query", query: query)
                       .distinct
    end
  end

  def selected_prompt_scope
    available_prompt_scopes.include?(params[:scope]) ? params[:scope] : "created"
  end

  def selected_prompt_search_in
    %w[all title tags content].include?(params[:search_in]) ? params[:search_in] : "all"
  end

  def related_prompt_ids_scope
    return profile_created_prompts_scope unless @can_view_profile_activity

    Prompt.where(id: profile_created_prompts_scope.select(:id))
          .or(Prompt.where(id: Favorite.where(user_id: @user.id).select(:prompt_id)))
          .or(Prompt.where(id: commented_comments_scope.select(:prompt_id)))
  end

  # Prompts do perfil (lista, números e filtros). S9: os anônimos só para o próprio dono.
  def profile_created_prompts_scope
    prompts = @can_view_profile_activity ? @user.created_prompts : @user.created_prompts.visible_to(current_user)
    return prompts if policy(@user).view_anonymous_prompts?

    prompts.where(is_anonymous: [ false, nil ])
  end

  def available_prompt_scopes
    @can_view_profile_activity ? %w[created favorited commented] : %w[created]
  end

  # Lista e cadastro (só admin): o padrão (página anterior ou início), porque /users também está fechado
  # para quem foi barrado e mandar para lá seria um laço. Perfil de alguém: volta para o perfil, que
  # qualquer logado vê.
  def forbidden_redirect
    case action_name
    when "index" then super
    when "new", "create" then super(t("users.flashes.create.forbidden"))
    else
      message_scope = action_name == "destroy" ? "destroy" : "update"
      redirect_to user_path(@user), flash: { error: t("users.flashes.#{message_scope}.forbidden") }
    end
  end

  def set_team_membership_options
    @available_teams = Team.order(:name)
    @user_team_memberships_by_team_id = @user.team_users.index_by(&:team_id)
  end

  # Só o "participa" de cada equipe (D2, T36): o cargo não vem do perfil, nem para o admin.
  def permitted_team_membership_params
    permitted_filters = @available_teams.map { |team| { team.id.to_s => [ :selected ] } }

    params.fetch(:team_memberships, ActionController::Parameters.new).permit(*permitted_filters).to_h
  end
end
