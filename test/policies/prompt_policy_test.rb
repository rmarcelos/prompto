require_relative "policy_test_case"

class PromptPolicyTest < PolicyTestCase
  setup do
    author = create_user("user", "autor")
    @prompt = create_prompt(author)
    add_actor(:autor, author)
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
