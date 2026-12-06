require_relative "policy_test_case"

class PromptPolicyTest < PolicyTestCase
  setup do
    author = create_user("user", "autor")
    @prompt = create_prompt(author)
    add_actor(:autor, author)
  end

  test "ações sem registro: listar e criar prompts" do
    assert_permissions %i[index? new? create?],
      visitante: [ false, false, false ],
      comum:     [ true,  true,  true  ],
      moderador: [ true,  true,  true  ],
      admin:     [ true,  true,  true  ] do |role|
      PromptPolicy.new(actor(role), Prompt)
    end
  end

  # Ver um prompt segue o escopo Prompt.visible_to: público para qualquer logado, privado só para o autor,
  # de equipe para o autor e os membros das equipes. Admin vê todos; moderador, não.
  test "ver um prompt segue a visibilidade" do
    author = actor(:autor)
    member = create_user("user", "membro")
    team = create_team(author)
    team.team_users.create!(user: member, is_group_mod: false)
    add_actor(:membro_da_equipe, member)

    prompts = {
      publico: @prompt,
      privado: create_prompt(author).tap { |prompt| prompt.update!(visibility: "private") },
      de_equipe: create_prompt(author).tap do |prompt|
        prompt.prompt_teams.create!(team: team, creator: author)
        prompt.update!(visibility: "team")
      end
    }

    assert_permissions %i[show?],
      visitante:        [ false ],
      comum:            [ true  ],
      moderador:        [ true  ],
      admin:            [ true  ],
      autor:            [ true  ],
      membro_da_equipe: [ true  ] do |role|
      PromptPolicy.new(actor(role), prompts[:publico])
    end

    assert_permissions %i[show?],
      visitante:        [ false ],
      comum:            [ false ],
      moderador:        [ false ],
      admin:            [ true  ],
      autor:            [ true  ],
      membro_da_equipe: [ false ] do |role|
      PromptPolicy.new(actor(role), prompts[:privado])
    end

    assert_permissions %i[show?],
      visitante:        [ false ],
      comum:            [ false ],
      moderador:        [ false ],
      admin:            [ true  ],
      autor:            [ true  ],
      membro_da_equipe: [ true  ] do |role|
      PromptPolicy.new(actor(role), prompts[:de_equipe])
    end
  end

  test "editar, excluir e favoritar um prompt" do
    assert_permissions %i[edit? update? destroy? favorite?],
      visitante: [ false, false, false, false ],
      comum:     [ false, false, false, true  ],
      moderador: [ false, false, true,  true  ],
      admin:     [ false, false, true,  true  ],
      autor:     [ true,  true,  true,  false ] do |role|
      PromptPolicy.new(actor(role), @prompt)
    end
  end

  # PromptsController#set_prompt busca o prompt fora do escopo de visibilidade só para quem exclui qualquer um.
  test "excluir qualquer prompt, inclusive os que a pessoa não enxerga" do
    assert_permissions %i[destroy_any?],
      visitante: [ false ],
      comum:     [ false ],
      moderador: [ true  ],
      admin:     [ true  ],
      autor:     [ false ] do |role|
      PromptPolicy.new(actor(role), Prompt)
    end
  end
end
