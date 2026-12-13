# T33 (B7): copiar o texto de um prompt registra um uso, no máximo 1 por pessoa por prompt por dia.
# A coluna used_on guarda o dia, no fuso do app (config.time_zone), e a chave primária (user_id, prompt_id, used_on)
# garante a regra no banco, também quando dois cliques chegam juntos. É o mesmo desenho das outras tabelas de ligação
# (favorites, prompt_tags, comment_votes, team_users). Com a chave, o destroy de um uso volta a funcionar: sem ela, o
# Rails não sabe qual linha apagar, e excluir um prompt com usos dava erro.
# O índice (user_id, prompt_id) sai porque a chave primária começa pelas mesmas colunas.
#
# Dados que já existem (o seed cria usos): o dia de cada uso vem do created_at. Se a mesma pessoa tiver mais de um uso
# no mesmo prompt no mesmo dia, fica o mais antigo, e o uses_count do prompt desconta os que saíram. Essa limpeza não
# volta no rollback, que só desfaz a estrutura.
class AddUsedOnToPromptUsages < ActiveRecord::Migration[8.1]
  def up
    add_column :prompt_usages, :used_on, :date
    fill_used_on_from_created_at
    remove_repeated_daily_usages
    change_column_null :prompt_usages, :used_on, false

    remove_index :prompt_usages, [ :user_id, :prompt_id ], name: "index_prompt_usages_on_user_id_and_prompt_id"
    execute "ALTER TABLE prompt_usages ADD PRIMARY KEY (user_id, prompt_id, used_on)"
  end

  def down
    execute "ALTER TABLE prompt_usages DROP CONSTRAINT prompt_usages_pkey"
    add_index :prompt_usages, [ :user_id, :prompt_id ], name: "index_prompt_usages_on_user_id_and_prompt_id"

    remove_column :prompt_usages, :used_on
  end

  private

  # O created_at é gravado em UTC; o dia é o do fuso do app, o mesmo do Date.current que o PromptUsage.record! usa.
  def fill_used_on_from_created_at
    execute <<~SQL.squish
      UPDATE prompt_usages
      SET used_on = (created_at AT TIME ZONE 'UTC' AT TIME ZONE #{connection.quote(Time.zone.tzinfo.name)})::date
    SQL
  end

  # Fica o uso mais antigo de cada pessoa em cada prompt em cada dia (o ctid desempata dois do mesmo instante), e o
  # uses_count desconta os apagados, como o counter_cache faria num destroy.
  def remove_repeated_daily_usages
    removed = select_value(<<~SQL.squish).to_i
      WITH removed AS (
        DELETE FROM prompt_usages AS repeated
        USING prompt_usages AS kept
        WHERE repeated.user_id = kept.user_id
          AND repeated.prompt_id = kept.prompt_id
          AND repeated.used_on = kept.used_on
          AND (repeated.created_at, repeated.ctid) > (kept.created_at, kept.ctid)
        RETURNING repeated.prompt_id
      ), discounted AS (
        UPDATE prompts
        SET uses_count = COALESCE(prompts.uses_count, 0) - removed_by_prompt.total
        FROM (SELECT prompt_id, count(*) AS total FROM removed GROUP BY prompt_id) AS removed_by_prompt
        WHERE prompts.id = removed_by_prompt.prompt_id
      )
      SELECT count(*) FROM removed
    SQL

    say "#{removed} uso(s) repetido(s) no mesmo dia apagado(s), com o uses_count dos prompts descontado" if removed.positive?
  end
end
