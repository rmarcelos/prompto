class Team < ApplicationRecord
  include HasPublicUuid

  belongs_to :creator, class_name: "User"
  belongs_to :updater, class_name: "User"

  has_many :prompt_teams, dependent: :destroy
  has_many :team_users, dependent: :destroy
  has_many :shared_prompts, through: :prompt_teams, source: :prompt
  has_many :users, through: :team_users

  validates :name, presence: true, uniqueness: true

  # O criador é sempre moderador da equipe e não sai dela (T1B).
  def created_by?(user) = user.present? && creator_id == user.id

  # T36 (D2): entrar (pela página da equipe ou pelo perfil) é sempre como membro, e o cargo de quem já participa não
  # muda: o cargo de moderador é dado por quem gerencia a equipe (TeamUsersController). Um INSERT só, que ignora o
  # vínculo que já existe (chave primária team_id + user_id): dois pedidos juntos não duplicam nem dão erro.
  # O criador sem vínculo (dado antigo) volta como moderador, como no perfil (Users::TeamMembershipSync).
  def join(user)
    TeamUser.insert({ team_id: id, user_id: user.id, is_group_mod: created_by?(user) })
  end

  # Sair apaga o vínculo (e o cargo junto). Os prompts que a pessoa compartilhou com a equipe continuam nela.
  def leave(user)
    return if created_by?(user)

    team_users.where(user: user).delete_all
  end
end
