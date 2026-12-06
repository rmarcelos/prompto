class Users::TeamMembershipSync
  # assign_roles: se o is_group_mod enviado vale. Sem ele (quem não é admin, S3/D2), a pessoa entra como
  # membro e o cargo de quem já está na equipe não muda; sair continua permitido.
  def initialize(user:, teams:, memberships:, assign_roles: false)
    @user = user
    @teams = teams
    @memberships = memberships
    @assign_roles = assign_roles
  end

  def call
    teams.each do |team|
      sync_team_membership(team)
    end
  end

  private

  attr_reader :user, :teams, :memberships, :assign_roles

  def sync_team_membership(team)
    existing_membership = user.team_users.find_by(team_id: team.id)
    requested_membership = memberships.fetch(team.id.to_s, {})
    selected = ActiveModel::Type::Boolean.new.cast(requested_membership["selected"])
    # Sem o campo, membro: false, nunca nulo.
    is_group_mod = ActiveModel::Type::Boolean.new.cast(requested_membership["is_group_mod"]) == true

    if team.creator_id == user.id
      membership = existing_membership || user.team_users.build(team: team)
      membership.is_group_mod = true
      membership.save!
      return
    end

    if selected
      membership = existing_membership || user.team_users.build(team: team, is_group_mod: false)
      membership.is_group_mod = is_group_mod if assign_roles
      membership.save!
    elsif existing_membership
      existing_membership.destroy!
    end
  end
end
