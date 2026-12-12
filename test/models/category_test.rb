require "test_helper"

# B4 (T30): o nome da categoria chega do editor como a pessoa digitou. Espaços sobrando não contam, e
# "Marketing" e "marketing" são a mesma categoria, na validação e no índice único em lower(name).
class CategoryTest < ActiveSupport::TestCase
  include ClassMethodReplacement

  setup do
    @user = User.create!(email: "category-#{SecureRandom.hex(4)}@example.com", name: "Pessoa", role: "user",
                         password: "123456", password_confirmation: "123456")
    @token = SecureRandom.hex(4)
  end

  test "B4: normaliza o nome (tira os espaços das pontas e junta os repetidos)" do
    category = create_category("  Gestão \t de\n  Pessoas #{@token}  ")

    assert_equal "Gestão de Pessoas #{@token}", category.reload.name
    assert_equal category, Category.find_by(name: " Gestão   de Pessoas #{@token}")
  end

  test "B4: o nome é único sem diferenciar maiúsculas e minúsculas, também no banco" do
    create_category("Marketing #{@token}")
    duplicate = build_category("  MARKETING #{@token.upcase} ")

    assert_not duplicate.valid?
    assert_equal [ "já está em uso" ], duplicate.errors[:name]
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end

  test "B4: o nome tem no máximo 50 caracteres e não pode ficar em branco" do
    assert build_category("x" * 50).valid?
    assert_equal [ "é muito longo (máximo: 50 caracteres)" ], build_category("x" * 51).tap(&:valid?).errors[:name]
    assert_equal [ "não pode ficar em branco" ], build_category(" \n ").tap(&:valid?).errors[:name]
  end

  test "B4: find_or_create_by_name devolve a existente em outra caixa ou cria uma nova" do
    existing = create_category("Vendas #{@token}")

    assert_no_difference -> { Category.count } do
      assert_equal existing, Category.find_or_create_by_name("  vendas   #{@token.upcase}", user: @user)
    end

    created = nil
    assert_difference -> { Category.count }, 1 do
      created = Category.find_or_create_by_name("Compras #{@token}", user: @user)
    end
    assert created.previously_new_record?
    assert_equal [ @user, @user ], [ created.creator, created.updater ]

    invalid = Category.find_or_create_by_name("", user: @user)
    assert invalid.new_record?
    assert_not_empty invalid.errors[:name]
  end

  # As duas corridas: a primeira busca não acha nada (a outra pessoa ainda não gravou) e, quando a gravação
  # roda, a categoria já existe.
  test "B4: corrida em que a validação barra (já está em uso) devolve a existente, sem 422" do
    existing = create_category("Corrida #{@token}")

    category = first_lookup_misses(Category) { Category.find_or_create_by_name("CORRIDA #{@token}", user: @user) }

    assert_equal existing, category
    assert_empty category.errors
  end

  test "B4: corrida em que o índice único barra (RecordNotUnique) devolve a existente, mesmo numa transação de fora" do
    existing = create_category("Empate #{@token}")
    insert_skipping_validation = ->(attributes) { Category.new(attributes).tap { |category| category.save!(validate: false) } }

    category = first_lookup_misses(Category) do
      replacing_class_method(Category, :create, insert_skipping_validation) do
        Category.transaction { Category.find_or_create_by_name("empate #{@token.upcase}", user: @user) }
      end
    end

    assert_equal existing, category
    assert_equal 1, Category.where("lower(name) = lower(?)", existing.name).count
  end

  test "T32: with_prompts_count traz a contagem de prompts de cada categoria, inclusive zero, numa consulta só" do
    used = create_category("Usada #{@token}")
    unused = create_category("Sem uso #{@token}")
    2.times { create_prompt(used) }

    counts = nil
    assert_queries_count(1) do
      counts = Category.with_prompts_count.alphabetical.where(id: [ used, unused ]).to_h { |category| [ category, category.prompts_count ] }
    end

    assert_equal({ unused => 0, used => 2 }, counts)
  end

  # Antes era restrict_with_exception: excluir uma categoria com prompts dava 500. A página de gestão mostra o erro.
  test "T32: categoria com prompts não é excluída: destroy devolve false com o erro, e os prompts ficam" do
    category = create_category("Em uso #{@token}")
    prompt = create_prompt(category)

    assert_not category.destroy

    assert_equal [ I18n.t("activerecord.errors.models.category.restrict_dependent_destroy.has_many") ], category.errors[:base]
    assert_equal category, prompt.reload.category
  end

  private

  def build_category(name) = Category.new(name: name, creator: @user, updater: @user)
  def create_category(name) = build_category(name).tap(&:save!)

  def create_prompt(category)
    Prompt.create!(title: "Prompt", description: "Descrição", content: "Conteúdo", category: category,
                   visibility: "public", is_anonymous: false, creator: @user, updater: @user)
  end
end
