require_relative "policy_test_case"

class CommentPolicyTest < PolicyTestCase
  setup do
    prompt_author = create_user("user", "autor-do-prompt")
    comment_author = create_user("user", "autor-do-comentario")
    prompt = create_prompt(prompt_author)
    @comment = prompt.comments.create!(content: "Sugestão", creator: comment_author, updater: comment_author)
    @removed_comment = prompt.comments.create!(content: "Removida", creator: create_user("user", "outro"),
                                               updater: prompt_author, deleted_at: Time.current)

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

  # Editar: só quem escreveu. Excluir: quem escreveu e a moderação (moderador e admin). Fixar e desafixar (D4): só o
  # autor do prompt.
  test "T34: editar, excluir, fixar e desafixar um comentário ativo" do
    assert_permissions %i[update? destroy? pin? unpin?],
      visitante:           [ false, false, false, false ],
      comum:               [ false, false, false, false ],
      moderador:           [ false, true,  false, false ],
      admin:               [ false, true,  false, false ],
      autor_do_prompt:     [ false, false, true,  true  ],
      autor_do_comentario: [ true,  true,  false, false ] do |role|
      CommentPolicy.new(actor(role), @comment)
    end
  end

  # O comentário removido (exclusão lógica) fica como está: ninguém edita, exclui de novo, fixa nem vota. Os votos que
  # ele tinha ficam. Desafixar continua com o autor do prompt (o remove! já solta o fixado).
  test "T34: comentário removido não é editado, excluído, fixado nem votado" do
    add_actor(:autor_do_removido, @removed_comment.creator)

    assert_permissions %i[update? destroy? pin? vote? unpin?],
      visitante:         [ false, false, false, false, false ],
      comum:             [ false, false, false, false, false ],
      moderador:         [ false, false, false, false, false ],
      admin:             [ false, false, false, false, false ],
      autor_do_prompt:   [ false, false, false, false, true  ],
      autor_do_removido: [ false, false, false, false, false ] do |role|
      CommentPolicy.new(actor(role), @removed_comment)
    end
  end
end
