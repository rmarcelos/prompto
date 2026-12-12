# D3 (B4): qualquer pessoa logada cria categoria pelo combobox do editor (T30); admin e moderador listam, criam,
# renomeiam, excluem e mesclam na página "Categorias e etiquetas" (T32). As ações e as respostas, iguais às das
# etiquetas, estão em TaxonomyManagement.
class CategoriesController < ApplicationController
  include TaxonomyManagement

  # Os avisos de TaxonomyManagement, que monta a chave com controller_name:
  # i18n-tasks-use t("categories.flashes.create.success")
  # i18n-tasks-use t("categories.flashes.create.existing")
  # i18n-tasks-use t("categories.flashes.update.success")
  # i18n-tasks-use t("categories.flashes.destroy.success")
  # i18n-tasks-use t("categories.flashes.merge.success")

  private

  def taxonomy_model = Category
  def merge_service = Categories::Merge
end
