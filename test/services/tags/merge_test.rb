require "test_helper"

# T32 (D3): mesclar etiquetas põe a de destino no lugar da de origem nos prompts dela. Um prompt que já tem a de
# destino fica só com ela, e nenhum prompt ganha etiqueta a mais: o limite Prompt::MAX_TAGS nunca é ultrapassado.
class Tags::MergeTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(email: "merge-tags-#{SecureRandom.hex(4)}@example.com", name: "Pessoa", role: "user",
                         password: "123456", password_confirmation: "123456")
    @token = SecureRandom.hex(4)
    @category = Category.create!(name: "Categoria mesclagem #{@token}", creator: @user, updater: @user)
    @source = create_tag("origem #{@token}")
    @target = create_tag("destino #{@token}")
  end

  test "T32: a de destino fica no lugar da de origem, sem repetir e sem passar do limite" do
    others = Array.new(Prompt::MAX_TAGS - 1) { |index| create_tag("outra #{index} #{@token}") }
    only_source = create_prompt(@source)
    both = create_prompt(@source, @target)
    full = create_prompt(@source, *others)
    untouched = create_prompt(*others)

    Tags::Merge.new(@source, into: @target).call

    assert_not Tag.exists?(@source.id)
    assert_equal [ @target.id ], only_source.reload.tag_ids
    assert_equal [ @target.id ], both.reload.tag_ids
    assert_equal [ @target, *others ].map(&:id).sort, full.reload.tag_ids.sort
    assert_equal others.map(&:id).sort, untouched.reload.tag_ids.sort
    assert [ only_source, both, full, untouched ].all?(&:valid?)
  end

  test "T32: se a exclusão falha, nenhum prompt muda de etiqueta (transação)" do
    only_source = create_prompt(@source)
    both = create_prompt(@source, @target)
    @source.define_singleton_method(:destroy!) { raise ActiveRecord::RecordNotDestroyed, "falha simulada" }

    assert_raises(ActiveRecord::RecordNotDestroyed) { Tags::Merge.new(@source, into: @target).call }

    assert_equal [ @source.id ], only_source.reload.tag_ids
    assert_equal [ @source.id, @target.id ].sort, both.reload.tag_ids.sort
    assert Tag.exists?(@source.id)
  end

  test "T32: a de destino precisa ser outra etiqueta" do
    prompt = create_prompt(@source)

    assert_raises(ArgumentError) { Tags::Merge.new(@source, into: Tag.find(@source.id)) }

    assert_equal [ @source.id ], prompt.reload.tag_ids
  end

  private

  def create_tag(name)
    Tag.create!(name: name, creator: @user, updater: @user)
  end

  def create_prompt(*tags)
    Prompt.create!(title: "Prompt mesclado", description: "Descrição", content: "Conteúdo", category: @category,
                   visibility: "private", is_anonymous: false, creator: @user, updater: @user, tags: tags)
  end
end
