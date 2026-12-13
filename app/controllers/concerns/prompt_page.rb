# A página do prompt (prompts/show, new e edit, todas pelo partial prompts/_editor): o que o editor precisa além do
# @prompt. O PromptsController monta por before_action, só o que cada ação usa. O CommentsController monta tudo para
# devolver a página do prompt com o erro (422) quando uma ação de comentário falha pelo HTML (T34).
module PromptPage
  extend ActiveSupport::Concern
  include CommentsSection

  private

  # A página de um prompt salvo, com o aviso de erro e o comentário que falhou no formulário de comentar.
  def render_prompt_page_with_error(message, new_comment: nil)
    flash.now[:error] = message
    set_categories
    set_prompt_permissions
    set_comments_context(new_comment)
    set_available_teams
    set_available_tags
    set_favorite_state
    set_prompt_team_shares
    render "prompts/show", status: :unprocessable_entity
  end

  def set_categories
    @categories = Category.alphabetical
  end

  def set_prompt_permissions
    prompt = @prompt || Prompt.new
    prompt_policy = policy(prompt)

    @can_edit_fields = prompt.new_record? || prompt_policy.update?
    @is_prompt_author = @can_edit_fields
    @can_destroy_prompt = prompt.persisted? && prompt_policy.destroy?
  end

  # Num prompt novo, a seção só avisa que é preciso salvar antes de comentar.
  def set_comments_context(new_comment = nil)
    return load_comments_section(@prompt, new_comment: new_comment) if @prompt&.persisted?

    @comments = []
    @existing_comment = nil
    @new_comment = Comment.new
  end

  def set_available_teams
    @available_teams = current_user.teams.order(:name)
  end

  def set_available_tags
    @available_tags = Tag.alphabetical
  end

  def set_favorite_state
    @can_toggle_favorite = @prompt.persisted? && policy(@prompt).favorite?
    @has_favorited = @prompt.persisted? && @prompt.favorite_active_for?(current_user)
  end

  def set_prompt_team_shares
    @prompt_team_shares = @prompt.prompt_teams.includes(:team).references(:team).order("teams.name")
  end
end
