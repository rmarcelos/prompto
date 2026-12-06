require "test_helper"

# T16 (S9): o ranking não credita prompts anônimos a quem os escreveu (isso revelaria o autor) e deixa de
# fora o usuário system, que herda a autoria de contas excluídas (T12). A T55 revê as métricas.
class Prompts::RankingQueryTest < ActiveSupport::TestCase
  setup do
    token = SecureRandom.hex(4)
    @author = create_user("autor-#{token}")
    @only_anonymous_author = create_user("so-anonimo-#{token}")
    fan = create_user("fa-#{token}")
    category = Category.create!(name: "Categoria ranking #{token}", color: "#123456", creator: @author, updater: @author)

    prompts = [
      create_prompt(@author, category, anonymous: false),
      create_prompt(@author, category, anonymous: true),
      create_prompt(@only_anonymous_author, category, anonymous: true),
      create_prompt(User.system_user, category, anonymous: false)
    ]

    # Cada prompt ganha 1 ponto em cada métrica: 1 curtida, 1 uso, criado e editado agora.
    prompts.each do |prompt|
      Favorite.create!(user: fan, prompt: prompt)
      PromptUsage.create!(user: fan, prompt: prompt)
      prompt.update_columns(updated_at: prompt.created_at + 1.second)
    end
  end

  test "S9: prompt anônimo não conta para o autor, e o system fica fora do ranking" do
    Prompts::RankingQuery::METRICS.each do |metric|
      scores = Prompts::RankingQuery.new(period: "general", metric: metric, limit: 10).call
                                    .to_h { |entry| [ entry[:user], entry[:score] ] }

      assert_equal 1, scores[@author], "#{metric}: o prompt anônimo contou para o autor"
      assert_not_includes scores.keys, @only_anonymous_author, "#{metric}: autor só de prompt anônimo entrou no ranking"
      assert_not_includes scores.keys, User.system_user, "#{metric}: o system entrou no ranking"
    end
  end

  private

  def create_user(handle)
    User.create!(email: "ranking-#{handle}@example.com", name: "Ranking #{handle}", role: "user",
                 password: "123456", password_confirmation: "123456")
  end

  def create_prompt(author, category, anonymous:)
    Prompt.create!(title: "Prompt ranking", description: "Descricao", content: "Conteudo", category: category,
                   visibility: "public", is_anonymous: anonymous, creator: author, updater: author)
  end
end
