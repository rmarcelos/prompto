class Category < ApplicationRecord
  # Nome único sem caixa e find_or_create_by_name, para criar pelo editor (D3).
  include CaseInsensitiveName

  NAME_MAX_LENGTH = 50

  belongs_to :creator, class_name: "User"
  belongs_to :updater, class_name: "User"

  has_many :prompts, dependent: :restrict_with_exception

  # B4: "  Marketing   digital " vira "Marketing digital", ao gravar e nas buscas por name.
  normalizes :name, with: ->(name) { name.squish }

  validates :name, length: { maximum: NAME_MAX_LENGTH }

  scope :alphabetical, -> { order(:name) }
end
