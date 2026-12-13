# D3 (T32): junta uma etiqueta em outra. Nos prompts da etiqueta de origem, a de destino fica no lugar dela; um prompt
# que já tem as duas fica só com a de destino. Nenhum prompt ganha etiqueta a mais, então o limite Prompt::MAX_TAGS
# nunca é ultrapassado. A de origem é excluída, tudo numa transação: se algo falhar, nada muda.
class Tags::Merge
  def initialize(tag, into:)
    raise ArgumentError, "a etiqueta de destino precisa ser outra" if into == tag

    @tag = tag
    @target = into
  end

  def call
    Tag.transaction do
      # Trava e recarrega as duas, sempre na mesma ordem: nenhum prompt ganha uma delas no meio (o que repetiria a
      # de destino no mesmo prompt), e duas mesclagens cruzadas não ficam esperando uma pela outra.
      [ tag, target ].sort_by(&:id).each(&:lock!)
      tag.prompt_tags.where(prompt_id: target.prompt_tags.select(:prompt_id)).delete_all
      tag.prompt_tags.update_all(tag_id: target.id)
      tag.destroy!
    end
  end

  private

  attr_reader :tag, :target
end
