# D3 (B4): qualquer pessoa logada cria categoria. O editor de prompt cria pelo combobox, por JSON: 201 com a
# categoria nova ou, se o nome já existe sem diferenciar maiúsculas e minúsculas, 200 com a existente.
# Sem JS, o HTML volta para a página anterior com o aviso: ainda não há formulário de categoria para
# renderizar com 422. Listar, renomear e excluir chegam com a página de gestão (T32), que traz esse formulário.
class CategoriesController < ApplicationController
  before_action :require_user
  before_action -> { authorize! Category }

  def create
    @category = Category.find_or_create_by_name(category_params[:name], user: current_user)

    if @category.persisted?
      respond_with_category
    else
      respond_with_errors
    end
  end

  private

  def category_params
    params.expect(category: [ :name ])
  end

  def respond_with_category
    respond_to do |format|
      format.html { redirect_back_or_to prompts_path, flash: { success: created_or_existing_message } }
      format.json { render json: @category.slice(:id, :name), status: @category.previously_new_record? ? :created : :ok }
    end
  end

  def created_or_existing_message
    if @category.previously_new_record?
      t("categories.flashes.create.success", name: @category.name)
    else
      t("categories.flashes.create.existing", name: @category.name)
    end
  end

  def respond_with_errors
    respond_to do |format|
      format.html { redirect_back_or_to prompts_path, flash: { error: @category.errors.full_messages.to_sentence } }
      format.json { render json: { errors: @category.errors.full_messages }, status: :unprocessable_entity }
    end
  end
end
