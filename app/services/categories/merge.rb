# D3 (T32): junta uma categoria em outra. Os prompts dela passam para a de destino, e ela é excluída, numa
# transação: se algo falhar, nada muda. É o jeito de excluir uma categoria com prompts e de juntar nomes que o
# índice único não barra, como "Educacao" e "Educação" (ele só ignora maiúsculas e minúsculas).
class Categories::Merge
  def initialize(category, into:)
    raise ArgumentError, "a categoria de destino precisa ser outra" if into == category

    @category = category
    @target = into
  end

  def call
    Category.transaction do
      # Trava e recarrega as duas, sempre na mesma ordem: nenhum prompt entra na de origem no meio, e duas
      # mesclagens cruzadas não ficam esperando uma pela outra.
      [ category, target ].sort_by(&:id).each(&:lock!)
      # update_all: o updated_at e o updater dos prompts não mudam, porque o conteúdo deles não foi editado.
      category.prompts.update_all(category_id: target.id)
      category.destroy!
    end
  end

  private

  attr_reader :category, :target
end
