# T34: a exclusão de comentário pela página passa a ser lógica (deleted_at): o texto sai da tela, e os votos ficam.
# A regra "um comentário por pessoa em cada prompt" passa a valer só para os ativos, senão quem removeu o próprio
# comentário não poderia comentar de novo. O índice único (prompt_id, creator_id) vira parcial, WHERE deleted_at IS NULL,
# com a mesma condição da validação do Comment.
# Antes de trocar o índice, a migração confere os dados e para com a lista:
# - na ida, se a mesma pessoa tiver dois comentários ativos no mesmo prompt (o índice de hoje já impede);
# - na volta, se a mesma pessoa tiver mais de um comentário no mesmo prompt (um removido e o novo, por exemplo). Qual
#   apagar é decisão de gente, não da migração.
class ScopeCommentsUniqueCreatorPerPromptToActive < ActiveRecord::Migration[8.1]
  INDEX_COLUMNS = [ :prompt_id, :creator_id ].freeze
  ACTIVE = "deleted_at IS NULL".freeze

  def up
    ensure_one_comment_per_person_and_prompt!(only_active: true)

    remove_index :comments, INDEX_COLUMNS, name: "index_comments_on_prompt_id_and_creator_id"
    add_index :comments, INDEX_COLUMNS, unique: true, where: ACTIVE, name: "index_comments_on_prompt_id_and_creator_id"
  end

  def down
    ensure_one_comment_per_person_and_prompt!(only_active: false)

    remove_index :comments, INDEX_COLUMNS, name: "index_comments_on_prompt_id_and_creator_id"
    add_index :comments, INDEX_COLUMNS, unique: true, name: "index_comments_on_prompt_id_and_creator_id"
  end

  private

  def ensure_one_comment_per_person_and_prompt!(only_active:)
    repeated = select_values(<<~SQL.squish)
      SELECT format('prompt %s, pessoa %s: comentários %s', prompt_id, creator_id, string_agg(id::text, ', ' ORDER BY id))
      FROM comments
      #{"WHERE #{ACTIVE}" if only_active}
      GROUP BY prompt_id, creator_id
      HAVING count(*) > 1
      ORDER BY prompt_id, creator_id
    SQL
    return if repeated.empty?

    raise ActiveRecord::MigrationError, <<~MESSAGE
      Há pessoas com mais de um #{only_active ? "comentário ativo" : "comentário (ativo ou removido)"} no mesmo prompt:
      #{repeated.map { |group| "  - #{group}" }.join("\n")}
      Deixe um só por pessoa em cada prompt (apague os outros) e rode a migração de novo.
    MESSAGE
  end
end
