class Category < ApplicationRecord
  NAME_MAX_LENGTH = 50

  belongs_to :creator, class_name: "User"
  belongs_to :updater, class_name: "User"

  has_many :prompts, dependent: :restrict_with_exception

  # B4: "  Marketing   digital " vira "Marketing digital", ao gravar e nas buscas por name.
  normalizes :name, with: ->(name) { name.squish }

  # Único sem diferenciar maiúsculas e minúsculas; no banco, o índice único em lower(name).
  validates :name, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: NAME_MAX_LENGTH }

  scope :alphabetical, -> { order(:name) }

  def self.find_by_name_ignoring_case(name)
    find_by("lower(name) = lower(?)", normalize_value_for(:name, name))
  end

  # D3: quem cria pelo editor recebe a categoria que já existe com o mesmo nome (sem diferenciar maiúsculas e
  # minúsculas) em vez de um erro. Sem nome válido, devolve a categoria não salva, com os erros.
  def self.find_or_create_by_name(name, user:)
    find_by_name_ignoring_case(name) || create_unless_taken(name, user)
  end

  # Outra pessoa pode gravar o mesmo nome entre a busca e a gravação. Quem chega depois recebe a existente, seja
  # a validação que barre (taken), seja o índice único (RecordNotUnique). O requires_new põe a gravação num
  # savepoint: dentro de uma transação de fora, o erro do índice desfaz só o savepoint, e a busca ainda roda.
  def self.create_unless_taken(name, user)
    category = transaction(requires_new: true) { create(name: name, creator: user, updater: user) }
    return category unless category.errors.of_kind?(:name, :taken)

    find_by_name_ignoring_case(name) || category
  rescue ActiveRecord::RecordNotUnique
    find_by_name_ignoring_case(name)
  end
  private_class_method :create_unless_taken
end
