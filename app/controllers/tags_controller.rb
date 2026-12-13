# D3 (B4): qualquer pessoa logada cria etiqueta pelo modal de etiquetas do editor (T31); admin e moderador listam,
# criam, renomeiam, excluem e mesclam na página "Categorias e etiquetas" (T32). As ações e as respostas, iguais às
# das categorias, estão em TaxonomyManagement.
class TagsController < ApplicationController
  include TaxonomyManagement

  # Os avisos de TaxonomyManagement, que monta a chave com controller_name:
  # i18n-tasks-use t("tags.flashes.create.success")
  # i18n-tasks-use t("tags.flashes.create.existing")
  # i18n-tasks-use t("tags.flashes.update.success")
  # i18n-tasks-use t("tags.flashes.destroy.success")
  # i18n-tasks-use t("tags.flashes.merge.success")

  private

  def taxonomy_model = Tag
  def merge_service = Tags::Merge
end
