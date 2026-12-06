class PromptTeamPolicy < ApplicationPolicy
  # Tirar o prompt de uma equipe: quem edita o prompt ou quem gerencia a equipe.
  def destroy?
    PromptPolicy.new(user, record.prompt).update? || TeamPolicy.new(user, record.team).manage?
  end
end
