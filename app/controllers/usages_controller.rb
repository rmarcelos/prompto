# T33 (B7): o JS de copiar (card, leitor e editor) chama esta ação depois de copiar o texto do prompt, sem esperar a
# resposta. Só JSON: 201 quando grava o uso do dia, 200 quando a pessoa já tinha usado o prompt hoje (nada é gravado),
# os dois com o uses_count do prompt. Sem login, 401 (Devise); prompt que a pessoa não vê, 404; o autor, 403.
class UsagesController < ApplicationController
  before_action :require_user
  before_action :set_prompt
  before_action -> { authorize! @prompt, :use? }

  def create
    recorded = PromptUsage.record!(prompt: @prompt, user: current_user)

    render json: { uses_count: @prompt.uses_count }, status: recorded ? :created : :ok
  end

  private

  def set_prompt
    @prompt = Prompt.visible_to(current_user).find_by_param!(params[:prompt_id])
  end
end
