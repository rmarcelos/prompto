require "test_helper"

# T33 (B7): copiar o texto de um prompt registra um uso, no máximo 1 por pessoa por prompt por dia. O dia é o do
# fuso do app (config.time_zone), e o banco garante a regra pela chave primária (user_id, prompt_id, used_on),
# também quando dois cliques chegam juntos. O counter_cache (uses_count) sobe só quando o uso é gravado.
class PromptUsageTest < ActiveSupport::TestCase
  include ClassMethodReplacement

  setup do
    token = SecureRandom.hex(4)
    @author = create_user("autor-#{token}")
    @reader = create_user("leitor-#{token}")
    category = Category.create!(name: "Categoria uso #{token}", creator: @author, updater: @author)
    @prompt = Prompt.create!(title: "Prompt uso #{token}", description: "Descricao", content: "Conteudo", category: category,
                             visibility: "public", is_anonymous: false, creator: @author, updater: @author)
  end

  test "B7: record! grava 1 uso por pessoa por prompt no dia, e o uses_count sobe 1" do
    updated_at = @prompt.updated_at

    assert PromptUsage.record!(prompt: @prompt, user: @reader)
    assert_not PromptUsage.record!(prompt: @prompt, user: @reader)

    usages = PromptUsage.where(prompt: @prompt, user: @reader)
    assert_equal [ Date.current ], usages.pluck(:used_on)
    assert_equal 1, @prompt.reload.uses_count
    # Usar não é editar: a "última edição" do prompt não muda.
    assert_equal updated_at, @prompt.updated_at
  end

  test "B7: no dia seguinte, a mesma pessoa grava um uso novo" do
    assert PromptUsage.record!(prompt: @prompt, user: @reader)

    travel 1.day do
      assert PromptUsage.record!(prompt: @prompt, user: @reader)
      assert_not PromptUsage.record!(prompt: @prompt, user: @reader)
    end

    assert_equal [ Date.current, Date.current + 1 ], PromptUsage.where(prompt: @prompt, user: @reader).order(:used_on).pluck(:used_on)
    assert_equal 2, @prompt.reload.uses_count
  end

  test "B7: cada pessoa conta um uso no dia" do
    other_reader = create_user("outro-leitor-#{SecureRandom.hex(4)}")

    assert PromptUsage.record!(prompt: @prompt, user: @reader)
    assert PromptUsage.record!(prompt: @prompt, user: other_reader)

    assert_equal 2, @prompt.reload.uses_count
  end

  test "B7: o banco recusa o segundo uso do mesmo dia, mesmo sem passar pelo record!" do
    PromptUsage.create!(prompt: @prompt, user: @reader)

    assert_raises(ActiveRecord::RecordNotUnique) do
      PromptUsage.transaction(requires_new: true) { PromptUsage.create!(prompt: @prompt, user: @reader) }
    end
    assert_equal 1, PromptUsage.where(prompt: @prompt, user: @reader).count
    assert_equal 1, @prompt.reload.uses_count
  end

  # A corrida de dois cliques: a conferência do primeiro não acha o uso, e o outro já gravou quando ele grava.
  test "B7: na corrida, record! devolve false, não grava outro e não sobe o uses_count" do
    PromptUsage.create!(prompt: @prompt, user: @reader)

    recorded = replacing_class_method(PromptUsage, :exists?, ->(*) { false }) do
      PromptUsage.record!(prompt: @prompt, user: @reader)
    end

    assert_equal false, recorded
    assert_equal 1, PromptUsage.where(prompt: @prompt, user: @reader).count
    assert_equal 1, @prompt.reload.uses_count
  end

  # Antes da T33, PromptUsage não tinha chave primária, e o dependent do Prompt quebrava ao excluir (500 no app).
  test "B7: excluir um prompt com usos apaga os usos" do
    other_reader = create_user("outro-leitor-#{SecureRandom.hex(4)}")
    [ @reader, other_reader ].each { |reader| PromptUsage.create!(prompt: @prompt, user: reader) }

    @prompt.destroy!

    assert_not Prompt.exists?(@prompt.id)
    assert_not PromptUsage.exists?(prompt_id: @prompt.id)
  end

  test "B7: excluir um uso desconta o uses_count" do
    PromptUsage.create!(prompt: @prompt, user: @reader)

    PromptUsage.find_by!(prompt: @prompt, user: @reader).destroy!

    assert_equal 0, @prompt.reload.uses_count
  end

  private

  def create_user(handle)
    User.create!(email: "uso-#{handle}@example.com", name: "Uso #{handle}", role: "user",
                 password: "123456", password_confirmation: "123456")
  end
end
