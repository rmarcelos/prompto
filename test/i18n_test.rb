require "test_helper"
require "i18n/tasks"

# T27 (B11): pt-BR e en têm as mesmas chaves, nenhuma chave usada no código fica sem tradução e nenhuma
# chave sobra sem uso. São as mesmas conferências do `bundle exec i18n-tasks health` (config/i18n-tasks.yml).
class I18nTest < ActiveSupport::TestCase
  setup do
    @i18n = I18n::Tasks::BaseTask.new
  end

  test "B11: nenhuma chave faltando entre pt-BR e en nem usada no código sem tradução" do
    missing_keys = @i18n.missing_keys
    assert_empty missing_keys,
                 "#{missing_keys.leaves.count} chaves faltando: rode `bundle exec i18n-tasks missing` para ver quais"
  end

  test "B11: nenhuma chave sem uso" do
    unused_keys = @i18n.unused_keys
    assert_empty unused_keys,
                 "#{unused_keys.leaves.count} chaves sem uso: rode `bundle exec i18n-tasks unused` para ver quais"
  end

  test "B11: as mesmas interpolações nos dois idiomas" do
    inconsistent = @i18n.inconsistent_interpolations
    assert_empty inconsistent, "#{inconsistent.leaves.count} chaves com %{...} diferentes entre pt-BR e en: " \
                               "rode `bundle exec i18n-tasks check-consistent-interpolations`"
  end

  test "B11: os arquivos de locale estão normalizados" do
    non_normalized = @i18n.non_normalized_paths
    assert_empty non_normalized, "arquivos fora da ordem: #{non_normalized.join(', ')}. " \
                                 "Rode `bundle exec i18n-tasks normalize`"
  end
end
