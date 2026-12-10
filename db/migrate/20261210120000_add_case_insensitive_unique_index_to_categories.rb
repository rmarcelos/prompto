# T30 (B4, D3): qualquer pessoa logada cria categoria pelo editor, e "Marketing" e "marketing" são a mesma
# categoria. O índice único passa de name para lower(name), o mesmo critério da validação do model.
# Antes de trocar o índice, a migração procura nomes que só diferem na caixa e para com a lista: decidir qual
# fica e para onde vão os prompts das outras é trabalho de gente (a página de gestão, T32), não da migração.
class AddCaseInsensitiveUniqueIndexToCategories < ActiveRecord::Migration[8.1]
  def change
    reversible { |direction| direction.up { ensure_no_names_differing_only_in_case! } }

    remove_index :categories, :name, unique: true, name: "index_categories_on_name"
    add_index :categories, "lower(name)", unique: true, name: "index_categories_on_lower_name"
  end

  private

  def ensure_no_names_differing_only_in_case!
    duplicates = select_values(<<~SQL.squish)
      SELECT string_agg(format('"%s" (id %s)', name, id), ', ' ORDER BY id)
      FROM categories
      GROUP BY lower(name)
      HAVING count(*) > 1
      ORDER BY lower(name)
    SQL
    return if duplicates.empty?

    raise ActiveRecord::MigrationError, <<~MESSAGE
      Há categorias com o mesmo nome, só com maiúsculas e minúsculas diferentes:
      #{duplicates.map { |group| "  - #{group}" }.join("\n")}
      Renomeie ou junte essas categorias (mova os prompts para uma delas e apague as outras) e rode a migração de novo.
    MESSAGE
  end
end
