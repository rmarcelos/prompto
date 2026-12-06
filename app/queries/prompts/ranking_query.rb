class Prompts::RankingQuery
  PERIODS = %w[general monthly weekly].freeze
  METRICS = %w[most_liked most_used most_created most_improved].freeze

  def initialize(period:, metric:, limit: 3)
    @period = PERIODS.include?(period) ? period : "weekly"
    @metric = METRICS.include?(metric) ? metric : "most_liked"
    @limit = limit
  end

  def call
    ranking_scores = scores
    return [] if ranking_scores.empty?

    ranked_user_ids = ranking_scores.sort_by { |user_id, score| [ -score, user_id ] }.first(limit).map(&:first)
    users_by_id = User.with_attached_avatar.where(id: ranked_user_ids).index_by(&:id)

    ranked_user_ids.filter_map do |user_id|
      user = users_by_id[user_id]
      next unless user

      { user: user, score: ranking_scores[user_id].to_i }
    end
  end

  private

  attr_reader :period, :metric, :limit

  def scores
    case metric
    when "most_used"
      scores_from_prompt_usages
    when "most_created"
      scores_from_created_prompts
    when "most_improved"
      scores_from_improved_prompts
    else
      scores_from_favorites
    end
  end

  def scores_from_favorites
    relation = ranked_prompts(:creator_id).joins(:favorites)
    relation = relation.where(favorites: { created_at: period_range }) if period_range
    relation.group(:creator_id).count("favorites.user_id")
  end

  def scores_from_prompt_usages
    relation = ranked_prompts(:creator_id).joins(:prompt_usages)
    relation = relation.where(prompt_usages: { created_at: period_range }) if period_range
    relation.group(:creator_id).count("prompt_usages.user_id")
  end

  def scores_from_created_prompts
    relation = ranked_prompts(:creator_id)
    relation = relation.where(created_at: period_range) if period_range
    relation.group(:creator_id).count
  end

  def scores_from_improved_prompts
    relation = ranked_prompts(:updater_id).where("prompts.updated_at > prompts.created_at")
    relation = relation.where(updated_at: period_range) if period_range
    relation.group(:updater_id).count
  end

  # S9: prompt anônimo não conta para ninguém (creditá-lo revelaria o autor), e o system, que herda a
  # autoria de contas excluídas, fica fora do ranking. Antes do limite, para não ocupar uma posição.
  # A T55 revê as métricas. is_anonymous aceita nulo, e nulo é "não anônimo".
  def ranked_prompts(user_column)
    Prompt.where(is_anonymous: [ false, nil ])
          .where.not(user_column => User.where(email: User::SYSTEM_EMAIL).select(:id))
  end

  def period_range
    case period
    when "monthly"
      Time.current.beginning_of_month..Time.current
    when "weekly"
      Time.current.beginning_of_week..Time.current
    end
  end
end
