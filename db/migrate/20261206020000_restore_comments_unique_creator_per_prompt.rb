# T1C: os comentários de contas excluídas passaram a ser apagados (Users::Deletion) e não vão mais para
# o usuário system, que era o único a poder ter dois comentários no mesmo prompt. A regra "um comentário
# por pessoa em cada prompt" volta a valer também no banco (desfaz a RelaxCommentsUniqueCreatorPerPrompt).
# Se o banco já tiver duplicatas, o add_index falha e a migração não muda nada (DDL em transação).
class RestoreCommentsUniqueCreatorPerPrompt < ActiveRecord::Migration[8.1]
  def change
    remove_index :comments, [ :prompt_id, :creator_id ]
    add_index :comments, [ :prompt_id, :creator_id ], unique: true
  end
end
