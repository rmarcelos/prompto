class Tag < ApplicationRecord
  # Nome único sem caixa e find_or_create_by_name, para criar pelo editor (D3).
  include CaseInsensitiveName

  # Etiqueta é um rótulo curto: aparece como selo no card e no botão de tags do editor.
  NAME_MAX_LENGTH = 30

  belongs_to :creator, class_name: "User"
  belongs_to :updater, class_name: "User"

  has_many :prompt_tags, dependent: :destroy
  has_many :prompts, through: :prompt_tags

  # B4: as etiquetas ficam em minúsculas, e "  Copy   Writing " vira "copy writing", ao gravar e nas buscas por name.
  normalizes :name, with: ->(name) { name.squish.downcase }

  validates :name, length: { maximum: NAME_MAX_LENGTH }

  scope :alphabetical, -> { order(:name) }
  # T32: a contagem de prompts de cada etiqueta (prompts_count), numa consulta só, para a página de gestão.
  scope :with_prompts_count, -> { left_joins(:prompt_tags).group(:id).select("tags.*", "COUNT(prompt_tags.prompt_id) AS prompts_count") }
end
