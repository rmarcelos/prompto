class User < ApplicationRecord
  include HasPublicUuid

  devise :database_authenticatable, :timeoutable, :validatable

  has_one_attached :avatar do |attachable|
    attachable.variant :thumbnail, resize_to_fill: [ 160, 160 ]
  end

  AVATAR_CONTENT_TYPES = [ "image/png", "image/jpeg" ].freeze
  AVATAR_MAX_SIZE = 200.kilobytes

  # Conta que recebe a autoria do conteúdo de contas excluídas (Users::Deletion). Os seeds a criam por
  # User.system_user. O e-mail é reservado (system_email_reserved).
  SYSTEM_EMAIL = "system@app.local".freeze

  attr_accessor :avatar_upload

  # Ligado só por User.system_user, ao criar a conta system: é o único caminho que grava o SYSTEM_EMAIL.
  # Não entra em nenhum permit.
  attr_accessor :creating_system_account

  # S13: no próprio perfil, trocar o e-mail ou a senha pede a senha atual (o equivalente ao
  # update_with_password do Devise, mas mudar só o nome não pede). O controller liga a conferência
  # (UserPolicy#require_current_password?). O attr_reader :current_password vem do Devise.
  attr_writer :current_password
  attr_accessor :current_password_required

  # 'dependent: :restrict_with_exception' é usado para forçar que antes de fazer uma exclusão de usuário, exista uma lógica que migre
  # o prompt dele para o usuário 'system', assim como os comentários (se system e deleted_at not null -> usuário deletado).
  # Essa lógica é o Users::Deletion: exclua usuários por ele, nunca com user.destroy direto.

  has_many :created_prompts, class_name: "Prompt", foreign_key: :creator_id, dependent: :restrict_with_exception, inverse_of: :creator
  has_many :updated_prompts, class_name: "Prompt", foreign_key: :updater_id, dependent: :restrict_with_exception, inverse_of: :updater
  has_many :created_comments, class_name: "Comment", foreign_key: :creator_id, dependent: :restrict_with_exception, inverse_of: :creator
  has_many :updated_comments, class_name: "Comment", foreign_key: :updater_id, dependent: :restrict_with_exception, inverse_of: :updater

  has_many :comment_votes, dependent: :destroy
  has_many :favorites, dependent: :destroy
  has_many :prompt_usages, dependent: :destroy
  has_many :team_users, dependent: :destroy
  has_many :teams, through: :team_users

  validates :name, presence: true,
                  length: { minimum: 2, maximum: 100 }

  validates :role, presence: true,
                  inclusion: { in: %w[admin moderator user] }

  validate :validate_avatar_upload
  validate :current_password_confirms_credentials_change, if: :current_password_required
  validate :system_email_reserved, if: :will_save_change_to_email?

  before_validation :normalize_email

  scope :admins, -> { where(role: "admin") }
  scope :moderators, -> { where(role: "moderator") }
  scope :regular_users, -> { where(role: "user") }

  # Sem seed (ex.: banco de teste), o system nasce aqui como nos seeds: papel user e senha aleatória.
  # Primeiro o find_by: com a conta já criada, o create_or_find_by! sozinho cairia na validação de
  # unicidade do Devise (RecordInvalid). Na corrida da primeira criação, o índice único de e-mail
  # barra a segunda gravação e o create_or_find_by! devolve a conta gravada pela outra.
  def self.system_user
    find_by(email: SYSTEM_EMAIL) || create_or_find_by!(email: SYSTEM_EMAIL) do |user|
      user.creating_system_account = true
      user.name = "System"
      user.role = "user"
      user.password = SecureRandom.base58(24)
    end
  end

  def system_user?
    email == SYSTEM_EMAIL
  end

  def admin?
    role == "admin"
  end

  def moderator?
    role == "moderator"
  end

  def regular_user?
    role == "user"
  end

  def avatar_attached?
    avatar.attached?
  end

  def avatar_content_type
    avatar.blob&.content_type if avatar_attached?
  end

  def avatar_variant
    return unless avatar_attached?

    avatar.variant(:thumbnail)
  end

  def avatar_data_uri
    return unless avatar_attached?

    Rails.application.routes.url_helpers.rails_blob_path(avatar, only_path: true)
  end

  private

  def normalize_email
    self.email = email.downcase.strip if email.present?
  end

  # Compara com a senha gravada no banco: o password= do Devise já trocou o encrypted_password em
  # memória, então o valid_password? compararia com a senha nova. Roda depois do normalize_email:
  # o mesmo e-mail com outra caixa ou espaços não conta como troca.
  def current_password_confirms_credentials_change
    return unless will_save_change_to_email? || will_save_change_to_encrypted_password?
    return if Devise::Encryptor.compare(self.class, encrypted_password_in_database, current_password)

    errors.add(:current_password, current_password.blank? ? :blank : :invalid)
  end

  # T1B: o system é achado pelo e-mail. Sem a conta no banco (sem seed), quem fosse cadastrado ou trocasse
  # o próprio e-mail para o SYSTEM_EMAIL viraria o system e herdaria o conteúdo das próximas exclusões.
  # Compara sem caixa e sem espaços. O erro é o de e-mail em uso, o mesmo de quando a conta já existe
  # (e só uma vez: a unicidade do Devise roda antes).
  def system_email_reserved
    return if creating_system_account || email.to_s.strip.downcase != SYSTEM_EMAIL

    errors.add(:email, :taken) unless errors.of_kind?(:email, :taken)
  end

  def validate_avatar_upload
    return if avatar_upload.blank?

    unless AVATAR_CONTENT_TYPES.include?(avatar_upload.content_type)
      errors.add(:avatar_upload, :invalid_content_type)
    end

    unless uploaded_avatar_signature_valid?
      errors.add(:avatar_upload, :invalid_content_type)
    end

    if avatar_upload.size.to_i > AVATAR_MAX_SIZE
      errors.add(:avatar_upload, :file_too_large, size: ActionController::Base.helpers.number_to_human_size(AVATAR_MAX_SIZE))
    end
  end

  def uploaded_avatar_signature_valid?
    signature = avatar_upload.read(8).to_s.bytes
    avatar_upload.rewind if avatar_upload.respond_to?(:rewind)

    signature == [ 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A ] || signature.first(3) == [ 0xFF, 0xD8, 0xFF ]
  end
end
