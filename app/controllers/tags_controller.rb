# D3 (B4): qualquer pessoa logada cria etiqueta. O editor de prompt cria pelo modal de etiquetas, por JSON: 201 com
# a etiqueta nova ou, se o nome já existe sem diferenciar maiúsculas e minúsculas, 200 com a existente.
# Sem JS, o HTML volta para a página anterior com o aviso: ainda não há formulário de etiqueta para
# renderizar com 422. Listar, renomear e excluir chegam com a página de gestão (T32), que traz esse formulário.
class TagsController < ApplicationController
  before_action :require_user
  before_action -> { authorize! Tag }

  def create
    @tag = Tag.find_or_create_by_name(tag_params[:name], user: current_user)

    if @tag.persisted?
      respond_with_tag
    else
      respond_with_errors
    end
  end

  private

  def tag_params
    params.expect(tag: [ :name ])
  end

  def respond_with_tag
    respond_to do |format|
      format.html { redirect_back_or_to prompts_path, flash: { success: created_or_existing_message } }
      format.json { render json: @tag.slice(:id, :name), status: @tag.previously_new_record? ? :created : :ok }
    end
  end

  def created_or_existing_message
    if @tag.previously_new_record?
      t("tags.flashes.create.success", name: @tag.name)
    else
      t("tags.flashes.create.existing", name: @tag.name)
    end
  end

  def respond_with_errors
    respond_to do |format|
      format.html { redirect_back_or_to prompts_path, flash: { error: @tag.errors.full_messages.to_sentence } }
      format.json { render json: { errors: @tag.errors.full_messages }, status: :unprocessable_entity }
    end
  end
end
