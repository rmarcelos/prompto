# T26 (D1): o construtor de blocos da Ajuda saiu, e a Ajuda nova será um site estático (T29).
# Apaga as tabelas dele, já com a coluna locale da 20260511001000. Com os blocos do drop_table,
# o rollback recria a estrutura (vazia).
class DropHelpTables < ActiveRecord::Migration[8.1]
  def change
    drop_table :help_guide_drafts do |t|
      t.string :key, null: false
      t.text :payload, null: false, default: '{"blocks":[]}'
      t.datetime :saved_at
      t.datetime :published_at
      t.string :locale, null: false, default: "pt-BR"
      t.timestamps
      t.index [ :key, :locale ], unique: true
    end

    drop_table :help_blocks do |t|
      t.string :uuid, null: false
      t.text :body, null: false
      t.string :style_variant, null: false, default: "card"
      t.integer :column_start, null: false, default: 1
      t.integer :column_span, null: false, default: 1
      t.integer :row_start, null: false, default: 1
      t.integer :row_span, null: false, default: 1
      t.string :locale, null: false, default: "pt-BR"
      t.timestamps
      t.index :uuid, unique: true
      t.index [ :row_start, :column_start ]
      t.index [ :locale, :row_start, :column_start ]
    end
  end
end
