require_relative "policy_test_case"

class TeamPolicyTest < PolicyTestCase
  setup do
    manager = create_user("user", "gestor")
    member = create_user("user", "membro")
    other_manager = create_user("user", "gestor-de-outra")

    @team = create_team(manager)
    @team.team_users.create!(user: manager, is_group_mod: true)
    @team.team_users.create!(user: member, is_group_mod: false)
    other_team = create_team(other_manager)
    other_team.team_users.create!(user: other_manager, is_group_mod: true)

    add_actor(:membro, member)
    add_actor(:gestor, manager)
    add_actor(:gestor_de_outra, other_manager)
  end

  # D6: /teams é aberto a qualquer logado; quem cria a equipe vira o gestor dela.
  test "ações sem registro: listar e criar equipes" do
    assert_permissions %i[index? new? create?],
      visitante:       [ false, false, false ],
      comum:           [ true,  true,  true  ],
      moderador:       [ true,  true,  true  ],
      admin:           [ true,  true,  true  ] do |role|
      TeamPolicy.new(actor(role), Team)
    end
  end

  # D6 e S11: qualquer logado vê a equipe e os membros, mas os e-mails só aparecem para quem a gerencia.
  test "ver a equipe: qualquer logado; ver os e-mails dos membros: só o gestor dela e o admin" do
    assert_permissions %i[show? view_member_emails?],
      visitante:       [ false, false ],
      comum:           [ true,  false ],
      moderador:       [ true,  false ],
      admin:           [ true,  true  ],
      membro:          [ true,  false ],
      gestor:          [ true,  true  ],
      gestor_de_outra: [ true,  false ] do |role|
      TeamPolicy.new(actor(role), @team)
    end
  end

  # Moderador (papel global) não gerencia equipes: gestor é o admin ou quem tem is_group_mod na equipe.
  test "gerenciar a equipe: só o gestor dela e o admin" do
    assert_permissions %i[manage? edit? update? destroy? manage_members?],
      visitante:       [ false, false, false, false, false ],
      comum:           [ false, false, false, false, false ],
      moderador:       [ false, false, false, false, false ],
      admin:           [ true,  true,  true,  true,  true  ],
      membro:          [ false, false, false, false, false ],
      gestor:          [ true,  true,  true,  true,  true  ],
      gestor_de_outra: [ false, false, false, false, false ] do |role|
      TeamPolicy.new(actor(role), @team)
    end
  end
end
