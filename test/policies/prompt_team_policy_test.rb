require_relative "policy_test_case"

class PromptTeamPolicyTest < PolicyTestCase
  setup do
    author = create_user("user", "autor")
    manager = create_user("user", "gestor")
    member = create_user("user", "membro")
    other_manager = create_user("user", "gestor-de-outra")

    team = create_team(manager)
    team.team_users.create!(user: manager, is_group_mod: true)
    team.team_users.create!(user: member, is_group_mod: false)
    other_team = create_team(other_manager)
    other_team.team_users.create!(user: other_manager, is_group_mod: true)

    @prompt_team = create_prompt(author).prompt_teams.create!(team: team, creator: author)

    add_actor(:autor, author)
    add_actor(:membro, member)
    add_actor(:gestor, manager)
    add_actor(:gestor_de_outra, other_manager)
  end

  test "tirar o prompt de uma equipe: autor do prompt, gestor da equipe e admin" do
    assert_permissions %i[destroy?],
      visitante:       [ false ],
      comum:           [ false ],
      moderador:       [ false ],
      admin:           [ true  ],
      autor:           [ true  ],
      membro:          [ false ],
      gestor:          [ true  ],
      gestor_de_outra: [ false ] do |role|
      PromptTeamPolicy.new(actor(role), @prompt_team)
    end
  end
end
