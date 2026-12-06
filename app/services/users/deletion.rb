# Exclui uma conta. Regra do dono (T1C, 06/12/2026): "Comentários e prompts privados são excluídos.
# Somente prompts públicos e em equipe vão para system."
# - Ficam, com o usuário system como autor e editor: os prompts públicos e de equipe que a pessoa criou.
# - Saem: os prompts privados dela (com os comentários e os votos deles, os favoritos, os usos e os
#   vínculos com etiquetas e equipes; as etiquetas e as equipes ficam), os comentários dela em qualquer
#   prompt (com os votos), e o que é só dela: favoritos, votos, usos, participações em equipe e o avatar.
# - Equipes, categorias, etiquetas e compartilhamentos com equipe que ela criou, e o que ela só editou,
#   ficam, com o system no lugar dela.
# Tudo numa transação: se algo falhar, nada muda.
class Users::Deletion
  # Recusa mesmo quando chamado direto (console, tarefa), sem passar pela UserPolicy.
  class NotAllowed < StandardError; end

  # As outras colunas que apontam para users em registros que ficam. prompts.creator_id é tratado à
  # parte (keep_shared_prompts), e comments.creator_id não entra: os comentários dela são apagados.
  # O teste do serviço confere, pelo schema, que nenhuma chave estrangeira para users ficou de fora.
  REASSIGNED_COLUMNS = {
    Prompt => %i[updater_id],
    Comment => %i[updater_id],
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

      keep_shared_prompts(system_user)
      destroy_private_prompts
      destroy_comments

      # Depois das exclusões: só sobra o que fica, e o updater do que foi apagado sumiu junto.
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

  # Só os públicos e os de equipe ficam. update_all: o updated_at não muda, porque não é edição de conteúdo.
  def keep_shared_prompts(system_user)
    Prompt.publics.or(Prompt.team_only).where(creator_id: user.id).update_all(creator_id: system_user.id)
  end

  # O que ainda tem a pessoa como autora é privado (ou sem visibilidade válida): sai com os dependentes
  # do Prompt (comentários e os votos deles, favoritos e os vínculos prompt_tags e prompt_teams; as
  # etiquetas e as equipes ficam). O contador dos favoritos e dos usos morre com o prompt.
  def destroy_private_prompts
    private_prompts = Prompt.where(creator_id: user.id)
    # PromptUsage não tem chave primária: o dependent: :destroy quebraria. Os usos saem antes, direto.
    PromptUsage.where(prompt_id: private_prompts.select(:id)).delete_all
    private_prompts.find_each(&:destroy!)
  end

  # Em qualquer prompt, com os votos (dependent: :destroy do Comment). Se era o comentário fixado de um
  # prompt, a chave estrangeira (on_delete: :nullify) deixa o prompt sem fixado.
  def destroy_comments
    Comment.where(creator_id: user.id).find_each(&:destroy!)
  end

  # Os usos da pessoa nos prompts que ficam. Sem chave primária, apaga direto e desconta uses_count.
  def delete_prompt_usages
    user.prompt_usages.group(:prompt_id).count.each do |prompt_id, count|
      Prompt.update_counters(prompt_id, uses_count: -count)
    end
    user.prompt_usages.delete_all
  end
end
