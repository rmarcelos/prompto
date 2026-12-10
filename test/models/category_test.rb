require "test_helper"

# B4 (T30): o nome da categoria chega do editor como a pessoa digitou. Espaços sobrando não contam, e
# "Marketing" e "marketing" são a mesma categoria, na validação e no índice único em lower(name).
class CategoryTest < ActiveSupport::TestCase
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

    category = first_lookup_misses { Category.find_or_create_by_name("CORRIDA #{@token}", user: @user) }

    assert_equal existing, category
    assert_empty category.errors
  end

  test "B4: corrida em que o índice único barra (RecordNotUnique) devolve a existente, mesmo numa transação de fora" do
    existing = create_category("Empate #{@token}")
    insert_skipping_validation = ->(attributes) { Category.new(attributes).tap { |category| category.save!(validate: false) } }

    category = first_lookup_misses do
      replacing_class_method(Category, :create, insert_skipping_validation) do
        Category.transaction { Category.find_or_create_by_name("empate #{@token.upcase}", user: @user) }
      end
    end

    assert_equal existing, category
    assert_equal 1, Category.where("lower(name) = lower(?)", existing.name).count
  end

  private

  def build_category(name) = Category.new(name: name, creator: @user, updater: @user)
  def create_category(name) = build_category(name).tap(&:save!)

  def first_lookup_misses(&block)
    original = Category.method(:find_by_name_ignoring_case)
    calls = 0
    replacing_class_method(Category, :find_by_name_ignoring_case, ->(name) { (calls += 1) == 1 ? nil : original.call(name) }, &block)
  end

  # Troca um método de classe durante o bloco. O Minitest 6 não traz mais o stub (minitest/mock).
  def replacing_class_method(klass, name, implementation)
    singleton = klass.singleton_class
    own_method = singleton.instance_method(name) if singleton.method_defined?(name, false) || singleton.private_method_defined?(name, false)
    singleton.define_method(name, implementation)
    yield
  ensure
    singleton.remove_method(name)
    singleton.define_method(name, own_method) if own_method
  end
end
