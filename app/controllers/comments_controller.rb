# Comentários de um prompt (T34). Cada pessoa tem um comentário ativo por prompt: cria, edita e exclui o seu; moderador
# e admin excluem qualquer um. A exclusão é lógica (Comment#remove!): o texto sai, os votos ficam, e quem removeu o
# próprio comentário pode comentar de novo. O autor do prompt fixa um comentário (D4), que vai para o topo.
# - JSON (o JS da página): a seção nova (comments_section_html) e a mensagem; 200 no sucesso, 422 na falha.
# - HTML: o sucesso volta para a seção (303); a falha devolve a página do prompt com o erro (422).
# Prompt que a pessoa não vê: 404, como no resto da seção (Prompt.visible_to). Ação que a política não deixa: 403.
class CommentsController < ApplicationController
  include PromptPage

  before_action :require_user
  before_action :set_prompt
  before_action :set_comment, except: :create
  before_action -> { authorize! @comment }, except: :create

  def create
    @new_comment = @prompt.comments.build(comment_params.merge(creator: current_user, updater: current_user))
    authorize! @new_comment

    if save_new_comment
      respond_with_section t("comments.flashes.create.success")
    else
      respond_with_error comment_error_message(@new_comment), new_comment: @new_comment
    end
  end

  def update
    if @comment.update(content: comment_params[:content], updater: current_user)
      respond_with_section t("comments.flashes.update.success")
    else
      respond_with_error comment_error_message(@comment)
    end
  end

  def destroy
    @comment.remove!(by: current_user)
    respond_with_section t("comments.flashes.destroy.success")
  end

  def pin
    if @prompt.pin_comment(@comment)
      respond_with_section t("comments.flashes.pin.success")
    else
      respond_with_error @prompt.errors.full_messages.to_sentence
    end
  end

  # Solta o fixado só se for este comentário: desafixar outro não muda nada.
  def unpin
    @prompt.pin_comment(nil) if @prompt.pinned_comment_id == @comment.id
    respond_with_section t("comments.flashes.unpin.success")
  end

  private

  def set_prompt
    @prompt = Prompt.visible_to(current_user).find_by_param!(params[:prompt_id])
  end

  # Só entre os comentários do prompt da URL: o de outro prompt dá 404 (e não pode ser fixado aqui).
  def set_comment
    @comment = @prompt.comments.find(params[:id])
  end

  def comment_params
    params.require(:comment).permit(:content)
  end

  # T1C: dois envios juntos passam os dois pela validação, e o índice único recusa o segundo INSERT. A resposta é a
  # mesma da validação, e não um 500.
  def save_new_comment
    @new_comment.save
  rescue ActiveRecord::RecordNotUnique
    @new_comment.errors.add(:creator_id, :taken)
    false
  end

  def respond_with_section(message)
    respond_to do |format|
      format.html { redirect_to prompt_path(@prompt, anchor: "comments-section"), status: :see_other, flash: { success: message } }
      format.json do
        load_comments_section(@prompt)
        render_comments_section(message, message_type: "success")
      end
    end
  end

  def respond_with_error(message, new_comment: nil)
    respond_to do |format|
      format.html { render_prompt_page_with_error(message, new_comment: new_comment) }
      format.json do
        load_comments_section(@prompt)
        render_comments_section(message, message_type: "error", status: :unprocessable_entity)
      end
    end
  end

  # "Já deixou um comentário neste prompt" sai sem o nome do campo; os outros erros, com ("Comentário não pode…").
  def comment_error_message(comment)
    creator_errors = comment.errors.messages_for(:creator_id)
    creator_errors.present? ? creator_errors.to_sentence : comment.errors.full_messages.to_sentence
  end
end
