require "test_helper"

# T32 (D3): mesclar categorias é o jeito de excluir uma categoria com prompts: eles passam para a de destino, e a de
# origem sai, numa transação.
class Categories::MergeTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(email: "merge-categories-#{SecureRandom.hex(4)}@example.com", name: "Pessoa", role: "user",
                         password: "123456", password_confirmation: "123456")
    @token = SecureRandom.hex(4)
    @source = create_category("Origem #{@token}")
    @target = create_category("Destino #{@token}")
  end

  test "T32: os prompts passam para a de destino e a de origem é excluída; o prompt não conta como editado" do
    prompts = Array.new(2) { create_prompt(@source) }
    target_prompt = create_prompt(@target)
    updated_at = prompts.map(&:updated_at)

    Categories::Merge.new(@source, into: @target).call

    assert_not Category.exists?(@source.id)
    assert_equal [ @target ] * 3, [ *prompts, target_prompt ].map { |prompt| prompt.reload.category }
    assert_equal updated_at, prompts.map(&:updated_at)
    assert_equal [ @user ] * 2, prompts.map(&:updater)
  end

  test "T32: se a exclusão falha, nenhum prompt muda de categoria (transação)" do
    prompt = create_prompt(@source)
    @source.define_singleton_method(:destroy!) { raise ActiveRecord::RecordNotDestroyed, "falha simulada" }

    assert_raises(ActiveRecord::RecordNotDestroyed) { Categories::Merge.new(@source, into: @target).call }

    assert_equal @source, prompt.reload.category
    assert Category.exists?(@source.id)
  end

  test "T32: a de destino precisa ser outra categoria" do
    prompt = create_prompt(@source)

    assert_raises(ArgumentError) { Categories::Merge.new(@source, into: Category.find(@source.id)) }

    assert_equal @source, prompt.reload.category
  end

  private

  def create_category(name)
    Category.create!(name: name, creator: @user, updater: @user)
  end

  def create_prompt(category)
    Prompt.create!(title: "Prompt mesclado", description: "Descrição", content: "Conteúdo", category: category,
                   visibility: "private", is_anonymous: false, creator: @user, updater: @user)
  end
end
