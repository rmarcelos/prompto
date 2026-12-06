# Apagar o comentário fixado (por exemplo, no dependent: :destroy ao excluir o prompt) dava
# InvalidForeignKey: prompts.pinned_comment_id ainda apontava para ele. Agora o banco solta o fixado.
class NullifyPinnedCommentOnCommentDelete < ActiveRecord::Migration[8.1]
  def change
    remove_foreign_key :prompts, :comments, column: :pinned_comment_id
    add_foreign_key :prompts, :comments, column: :pinned_comment_id, on_delete: :nullify
  end
end
