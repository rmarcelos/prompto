class Prompt < ApplicationRecord
    include HasPublicUuid

    MAX_TAGS = 3

    attr_accessor :selected_team_ids_for_validation

    # Associations
    belongs_to :pinned_comment, class_name: "Comment", optional: true
    belongs_to :creator, class_name: "User", inverse_of: :created_prompts
    belongs_to :updater, class_name: "User", inverse_of: :updated_prompts

    has_many :comments, dependent: :destroy
    has_many :favorites, dependent: :destroy
    has_many :prompt_teams, dependent: :destroy
    # Os usos saem num DELETE só: não têm callback, e o uses_count vai embora com o prompt (T33).
    has_many :prompt_usages, dependent: :delete_all

    belongs_to :category

    has_many :prompt_tags, dependent: :destroy
    has_many :teams, through: :prompt_teams
    has_many :tags, through: :prompt_tags

    validates :title, presence: true, length: { maximum: 255 }
    validates :content, presence: true
    validates :description, presence: true
    validates :category_id, presence: true
    validates :visibility, inclusion: { in: %w[public private team] }
    validate :pinned_comment_from_this_prompt, if: :will_save_change_to_pinned_comment_id?
    validate :tags_within_limit
    validate :teams_required_for_team_visibility

    # Scopes
    scope :publics, -> { where(visibility: 'public') }
    scope :privates, -> { where(visibility: 'private') }
    scope :team_only, -> { where(visibility: 'team') }
    scope :recent, -> { order(created_at: :desc) }
    scope :visible_to, lambda { |user|
        return all if user&.admin?
        return publics if user.blank?

        shared_team_ids = user.team_ids.presence || [-1]

        left_outer_joins(:prompt_teams)
            .where(
                'prompts.visibility = :public_visibility OR prompts.creator_id = :user_id OR (prompts.visibility = :team_visibility AND prompt_teams.team_id IN (:shared_team_ids))',
                public_visibility: 'public',
                team_visibility: 'team',
                user_id: user.id,
                shared_team_ids: shared_team_ids
            )
            .distinct
    }

    # # Callbacks
    # after_create :increment_user_prompts_count

    # Methods
    def favorited_by?(user)
        return false if user.blank?

        favorites.exists?(user_id: user.id)
    end

    def favorite_active_for?(user)
        return false if user.blank?

        creator_id == user.id || favorited_by?(user)
    end

    # Fixar (D4, T34): o autor fixa um comentário ativo do próprio prompt (pinned_comment_from_this_prompt); com nil,
    # solta. Fixar não é editar o prompt: o updated_at ("última edição") não muda. Se não salvar, o fixado volta ao
    # que estava (a seção devolvida com o erro não mostra como fixado o que não foi), e os erros ficam em errors.
    def pin_comment(comment)
        self.pinned_comment = comment
        return true if save(touch: false)

        restore_attributes([ :pinned_comment_id ])
        false
    end

    private

    # S8: só um comentário do próprio prompt pode ser fixado. Isso já garante que cada comentário
    # fica fixado em um prompt só (a antiga validação de unicidade). Num prompt novo, `comments` é vazio.
    # T34: e só um comentário ativo (o removido, com deleted_at, não volta para o topo).
    # Só quando o fixado muda: um prompt com fixado inválido gravado antes da correção continua editável.
    def pinned_comment_from_this_prompt
        return if pinned_comment_id.nil? || comments.active.exists?(pinned_comment_id)

        errors.add(:pinned_comment, :invalid)
    end

    def tags_within_limit
        return if tags.size <= MAX_TAGS

        errors.add(:tags, :too_many_associations, count: MAX_TAGS)
    end

    def teams_required_for_team_visibility
        return unless visibility == 'team'

        if selected_team_ids_for_validation.nil?
            return if teams.exists? || prompt_teams.any?
        else
            return if selected_team_ids_for_validation.any?
        end

        errors.add(:teams, :team_visibility_required)
    end

end