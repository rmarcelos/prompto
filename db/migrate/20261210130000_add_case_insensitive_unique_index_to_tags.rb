# T31 (B4, D3): qualquer pessoa logada cria etiqueta pelo editor, e "IA" e "ia" são a mesma etiqueta. Tag já grava
# o nome em minúsculas, então o índice único em name barra a repetição de quem passa pelo model. O índice em
# lower(name) garante a regra no próprio banco (SQL direto e insert_all não passam pelo model) e é o que a
# validação sem caixa e Tag.find_by_name_ignoring_case consultam. É o mesmo critério das categorias (T30).
# Antes de trocar o índice, a migração procura nomes que só diferem na caixa e para com a lista: decidir qual
# fica e para onde vão os prompts das outras é trabalho de gente (a página de gestão, T32), não da migração.
class AddCaseInsensitiveUniqueIndexToTags < ActiveRecord::Migration[8.1]
  def change
    reversible { |direction| direction.up { ensure_no_names_differing_only_in_case! } }

    remove_index :tags, :name, unique: true, name: "index_tags_on_name"
    add_index :tags, "lower(name)", unique: true, name: "index_tags_on_lower_name"
  end

  private

  def ensure_no_names_differing_only_in_case!
    duplicates = select_values(<<~SQL.squish)
      SELECT string_agg(format('"%s" (id %s)', name, id), ', ' ORDER BY id)
      FROM tags
      GROUP BY lower(name)
      HAVING count(*) > 1
      ORDER BY lower(name)
    SQL
    return if duplicates.empty?

    raise ActiveRecord::MigrationError, <<~MESSAGE
      Há etiquetas com o mesmo nome, só com maiúsculas e minúsculas diferentes:
      #{duplicates.map { |group| "  - #{group}" }.join("\n")}
      Junte essas etiquetas (troque nos prompts a etiqueta repetida pela que fica e apague a repetida) e rode a migração de novo.
    MESSAGE
  end
end
