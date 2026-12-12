class Category < ApplicationRecord
  # Nome único sem caixa e find_or_create_by_name, para criar pelo editor (D3).
  include CaseInsensitiveName

  NAME_MAX_LENGTH = 50

  belongs_to :creator, class_name: "User"
  belongs_to :updater, class_name: "User"

  # T32: uma categoria com prompts não sai direto: o destroy devolve false com o erro, que a página de gestão mostra.
  # Ela sai pela mesclagem (Categories::Merge), que passa os prompts para outra categoria.
  has_many :prompts, dependent: :restrict_with_error

  # B4: "  Marketing   digital " vira "Marketing digital", ao gravar e nas buscas por name.
  normalizes :name, with: ->(name) { name.squish }

  validates :name, length: { maximum: NAME_MAX_LENGTH }

  scope :alphabetical, -> { order(:name) }
  # T32: a contagem de prompts de cada categoria (prompts_count), numa consulta só, para a página de gestão.
  scope :with_prompts_count, -> { left_joins(:prompts).group(:id).select("categories.*", "COUNT(prompts.id) AS prompts_count") }
end
