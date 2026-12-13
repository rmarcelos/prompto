# D3: categorias (CategoriesController) e etiquetas (TagsController) têm as mesmas ações e respostas.
# - Criar pelo editor de prompt: qualquer pessoa logada, por JSON (T30, T31). 201 com a nova; 200 com a que já existe
#   com o mesmo nome, sem diferenciar maiúsculas e minúsculas; 422 com { errors: [...] }.
# - Página "Categorias e etiquetas" (T32), de admin e moderador, por HTML: listar, criar, renomear e excluir. Sucesso
#   volta para a lista; falha de validação mostra a lista de novo, com 422 e o erro na própria linha (regra 1).
# - Excluir com um destino (target_name) mescla: os prompts passam para o destino, numa transação (merge_service).
# Quem inclui define taxonomy_model e merge_service. As views usam @records (a lista, com prompts_count),
# @new_record (o formulário de criar), @record (o registro da ação que falhou) e @target_name (o destino digitado).
# Os avisos ficam em "<controller>.flashes" (cada controller lista as chaves para o i18n-tasks).
module TaxonomyManagement
  extend ActiveSupport::Concern

  # Por pessoa e por controller. Por pessoa, e não por IP: numa instalação por empresa (D10), todos podem sair pelo
  # mesmo IP.
  CREATIONS_PER_MINUTE = 10

  included do
    before_action :require_user
    before_action -> { authorize! taxonomy_model }
    # Pelo HTML, criar é o formulário da página de gestão; pelo editor (JSON), qualquer pessoa logada cria (D3).
    before_action -> { authorize! taxonomy_model, :index? }, only: :create, unless: -> { request.format.json? }
    before_action :set_record, only: %i[update destroy]
    rate_limit to: CREATIONS_PER_MINUTE, within: 1.minute, only: :create, by: -> { current_user.id }, with: :too_many_creations
  end

  def index
    load_records
  end

  def create
    @new_record = taxonomy_model.find_or_create_by_name(name_param, user: current_user)
    created = @new_record.previously_new_record?

    respond_to do |format|
      if @new_record.persisted?
        format.html { redirect_to_index t("#{controller_name}.flashes.create.#{created ? 'success' : 'existing'}", name: @new_record.name) }
        format.json { render json: @new_record.slice(:id, :name), status: created ? :created : :ok }
      else
        format.html { render_index_with_errors }
        format.json { render json: { errors: @new_record.errors.full_messages }, status: :unprocessable_entity }
      end
    end
  end

  def update
    if @record.update(name: name_param, updater: current_user)
      redirect_to_index t("#{controller_name}.flashes.update.success", name: @record.name)
    else
      render_index_with_errors
    end
  end

  # Sem destino, exclui: a etiqueta sai dos prompts; a categoria com prompts recusa (restrict_with_error).
  def destroy
    return merge if params[:target_name].present?

    if @record.destroy
      redirect_to_index t("#{controller_name}.flashes.destroy.success", name: @record.name)
    else
      render_index_with_errors
    end
  end

  private

  def set_record
    @record = taxonomy_model.find(params[:id])
  end

  def name_param
    params.expect(taxonomy_model.model_name.param_key => [ :name ])[:name]
  end

  # O destino vem pelo nome, da lista da página (datalist), e é achado sem diferenciar maiúsculas e minúsculas.
  def merge
    authorize! @record, :merge?
    @target_name = params[:target_name].to_s
    target = taxonomy_model.find_by_name_ignoring_case(@target_name)

    if target.nil?
      @record.errors.add(:base, :merge_target_not_found, name: @target_name.squish)
    elsif target == @record
      @record.errors.add(:base, :merge_target_same)
    else
      merge_service.new(@record, into: target).call
      return redirect_to_index t("#{controller_name}.flashes.merge.success", name: @record.name, target: target.name)
    end

    render_index_with_errors
  end

  # load: a view pergunta se a lista está vazia antes de mostrá-la, e assim não faz uma consulta a mais para isso.
  def load_records
    @records = taxonomy_model.with_prompts_count.alphabetical.load
    @new_record ||= taxonomy_model.new
  end

  def render_index_with_errors
    load_records
    render :index, status: :unprocessable_entity
  end

  # 303: depois de PATCH e DELETE, o navegador busca a lista com GET.
  def redirect_to_index(message)
    redirect_to url_for(action: :index), status: :see_other, flash: { success: message }
  end

  def too_many_creations
    message = t("flashes.too_many_creations")

    respond_to do |format|
      format.html { redirect_to url_for(action: :index), flash: { error: message } }
      format.json { render json: { errors: [ message ] }, status: :too_many_requests }
    end
  end
end
