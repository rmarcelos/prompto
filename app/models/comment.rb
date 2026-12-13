class Comment < ApplicationRecord
  belongs_to :prompt
  belongs_to :creator, class_name: "User", inverse_of: :created_comments
  belongs_to :updater, class_name: "User", inverse_of: :updated_comments

  has_many :comment_votes, dependent: :destroy

  validates :content, presence: true
  # T34: quem apaga todo o texto no editor deixa marcação sem texto (<br>, <p><br></p>, &nbsp;), que passava no
  # presence e gravava um comentário invisível. Só olha o texto quando ele muda: votar ou remover não depende dele.
  validate :content_with_visible_text, if: :will_save_change_to_content?
  # Um comentário ativo por pessoa em cada prompt (também no banco, pelo índice único parcial em deleted_at IS NULL). O
  # removido (T34) não conta: quem remove o próprio comentário pode comentar de novo. Desde a T1C, os comentários de
  # contas excluídas são apagados de fato (Users::Deletion), e o system não herda nenhum.
  validates :creator_id, uniqueness: { scope: :prompt_id, conditions: -> { where(deleted_at: nil) } }, unless: :deleted?

  scope :active, -> { where(deleted_at: nil) }
  # Ordem da seção de comentários: os ativos antes dos removidos; em cada grupo, o mais votado primeiro, e o mais
  # antigo desempata. O fixado vai para o topo na própria seção (CommentsSection).
  scope :most_voted_first, -> { order(Arel.sql("comments.deleted_at IS NOT NULL"), votes_score: :desc, id: :asc) }

  # Exclusão lógica (T34): o texto sai da tela ("Comentário removido"), os votos ficam, e o updater guarda quem removeu
  # (a pessoa, um moderador ou um admin). Se era o fixado do prompt, deixa de ser: a FK com on_delete: :nullify (T17)
  # só solta o fixado quando o comentário sai do banco. A exclusão de conta continua apagando de fato (T1C).
  def remove!(by:)
    transaction do
      update!(deleted_at: Time.current, updater: by)
      prompt.update_column(:pinned_comment_id, nil) if prompt.pinned_comment_id == id
    end
  end

  def vote_value_for(user)
    return 0 if user.blank?

    comment_votes.find { |vote| vote.user_id == user.id }&.value.to_i
  end

  def upvoted_by?(user)
    vote_value_for(user) == 1
  end

  def downvoted_by?(user)
    vote_value_for(user) == -1
  end

  def score
    votes_score.to_i
  end

  def deleted?
    deleted_at.present?
  end

  private

  def content_with_visible_text
    return if content.blank? || Nokogiri::HTML5.fragment(content).text.present?

    errors.add(:content, :blank)
  end
end
