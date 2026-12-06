# Exclui uma conta sem perder o que ela publicou: prompts, comentários, equipes, categorias,
# etiquetas e compartilhamentos com equipe ficam, com o usuário system como autor e editor.
# O que é só da pessoa sai: favoritos, votos, usos, participações em equipe e o avatar.
# Tudo numa transação: se algo falhar, nada muda.
class Users::Deletion
  # Recusa mesmo quando chamado direto (console, tarefa), sem passar pela UserPolicy.
  class NotAllowed < StandardError; end

  # Toda coluna que aponta para users num registro que fica. O teste do serviço confere, pelo schema,
  # que nenhuma chave estrangeira para users ficou de fora.
  REASSIGNED_COLUMNS = {
    Prompt => %i[creator_id updater_id],
    Comment => %i[creator_id updater_id],
    Team => %i[creator_id updater_id],
    Category => %i[creator_id updater_id],
    Tag => %i[creator_id updater_id],
    PromptTeam => %i[creator_id]
  }.freeze

  def initialize(user:)
    @user = user
  end

  def call
    User.transaction do
      ensure_deletable!

      # Recarrega e trava a linha: associações já carregadas em memória não barram o destroy!
      # (restrict_with_exception olha a memória antes do banco), e nada novo da pessoa entra no meio.
      user.lock!
      system_user = User.system_user

      REASSIGNED_COLUMNS.each do |model, columns|
        columns.each { |column| model.where(column => user.id).update_all(column => system_user.id) }
      end

      delete_prompt_usages

      # Favoritos, votos e participações em equipe saem pelo dependent: :destroy do User (com os
      # contadores e a pontuação dos comentários acompanhando). O avatar também: o has_one_attached
      # apaga o anexo e purga o arquivo depois do commit.
      user.destroy!
    end
  end

  private

  attr_reader :user

  def ensure_deletable!
    raise NotAllowed, "o usuário system não pode ser excluído" if user.system_user?
    return unless user.admin?

    # Trava as linhas de admin, sempre na mesma ordem e antes da linha do usuário: se dois admins se
    # excluem ao mesmo tempo, a segunda exclusão espera a primeira terminar e encontra um admin só.
    raise NotAllowed, "o último admin não pode ser excluído" if User.admins.order(:id).lock.ids == [ user.id ]
  end

  # PromptUsage não tem chave primária: o dependent: :destroy quebraria. Apaga direto e desconta uses_count.
  def delete_prompt_usages
    user.prompt_usages.group(:prompt_id).count.each do |prompt_id, count|
      Prompt.update_counters(prompt_id, uses_count: -count)
    end
    user.prompt_usages.delete_all
  end
end
