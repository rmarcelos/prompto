require_relative "policy_test_case"

class CommentPolicyTest < PolicyTestCase
  setup do
    prompt_author = create_user("user", "autor-do-prompt")
    comment_author = create_user("user", "autor-do-comentario")
    prompt = create_prompt(prompt_author)
    @comment = prompt.comments.create!(content: "Sugestão", creator: comment_author, updater: comment_author)

    add_actor(:autor_do_prompt, prompt_author)
    add_actor(:autor_do_comentario, comment_author)
  end

  # O voto no próprio comentário é recusado pelo model (CommentVote#author_cannot_like_own_comment),
  # com mensagem própria; a política só exige login. A visibilidade do prompt vem de Prompt.visible_to.
  test "comentar e votar: qualquer logado" do
    assert_permissions %i[create? vote?],
      visitante:           [ false, false ],
      comum:               [ true,  true  ],
      moderador:           [ true,  true  ],
      admin:               [ true,  true  ],
      autor_do_prompt:     [ true,  true  ],
      autor_do_comentario: [ true,  true  ] do |role|
      CommentPolicy.new(actor(role), @comment)
    end
  end
end
