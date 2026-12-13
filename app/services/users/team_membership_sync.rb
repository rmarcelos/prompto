class Users::TeamMembershipSync
  # Pelo perfil (D2, S3/T14, T36), só "participa ou não", para o dono e para o admin: quem entra entra como membro e o
  # cargo de quem já participa não muda (Team#join); sair continua permitido (Team#leave). O cargo de moderador é dado
  # na página da equipe, por quem a gerencia.
  def initialize(user:, teams:, memberships:)
    @user = user
    @teams = teams
    @memberships = memberships
  end

  def call
    teams.each do |team|
      sync_team_membership(team)
    end
  end

  private

  attr_reader :user, :teams, :memberships

  def sync_team_membership(team)
    requested_membership = memberships.fetch(team.id.to_s, {})
    selected = ActiveModel::Type::Boolean.new.cast(requested_membership["selected"])

    # O criador é sempre moderador e não sai (T1B): o vínculo dele volta, ou volta a ser de moderador, se faltar.
    if team.created_by?(user)
      membership = user.team_users.find_by(team_id: team.id) || user.team_users.build(team: team)
      membership.is_group_mod = true
      membership.save!
    elsif selected
      team.join(user)
    else
      team.leave(user)
    end
  end
end
