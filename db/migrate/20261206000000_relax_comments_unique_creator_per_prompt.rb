# Comentários de contas excluídas passam para o usuário system (Users::Deletion), e ele pode acabar
# com mais de um comentário no mesmo prompt. A regra "um comentário por pessoa em cada prompt"
# continua na validação do Comment, que não vale para o system. O índice fica, sem ser único.
class RelaxCommentsUniqueCreatorPerPrompt < ActiveRecord::Migration[8.1]
  def change
    remove_index :comments, [ :prompt_id, :creator_id ], unique: true
    add_index :comments, [ :prompt_id, :creator_id ]
  end
end
