# Quem pode fazer o quê: as regras ficam em app/policies (uma classe <Model>Policy por recurso).
# O controller chama authorize!(registro) antes de agir, e as views usam policy(registro).acao?
# para esconder o que a pessoa não pode fazer. Esconder o botão não substitui o authorize!.
module Authorization
  extend ActiveSupport::Concern

  class NotAuthorized < StandardError; end

  included do
    rescue_from NotAuthorized, with: :forbidden
    helper_method :policy
  end

  private

  # A classe serve para ações sem registro (new, create, index): policy(User).create?
  def policy(record)
    policy_class = "#{record.is_a?(Class) ? record : record.class}Policy".constantize
    policy_class.new(current_user, record)
  end

  def authorize!(record, action = "#{action_name}?")
    raise NotAuthorized unless policy(record).public_send(action)
  end

  def forbidden
    respond_to do |format|
      format.html { forbidden_redirect }
      format.json { head :forbidden }
    end
  end

  # Padrão: volta para a página anterior (ou o início) com o aviso. O controller sobrescreve quando
  # o recurso tem uma página melhor para voltar ou uma mensagem própria.
  # Se a página anterior é a própria página negada (ex.: paginação de uma lista que a pessoa deixou de
  # poder ver), voltar para ela seria um laço de redirecionamento: vai para o início.
  def forbidden_redirect(message = t("flashes.forbidden"))
    return redirect_to(root_path, flash: { error: message }) if referer_is_current_page?

    redirect_back_or_to root_path, flash: { error: message }
  end

  def referer_is_current_page?
    URI.parse(request.referer.to_s).path == request.path
  rescue URI::Error
    false
  end
end
