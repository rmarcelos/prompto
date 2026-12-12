require "test_helper"

# B4 (T31): o nome da etiqueta chega do editor como a pessoa digitou. As etiquetas ficam em minúsculas, espaços
# sobrando não contam, e "IA" e "ia" são a mesma etiqueta, na validação e no índice único em lower(name).
class TagTest < ActiveSupport::TestCase
  include ClassMethodReplacement

  setup do
    @user = User.create!(email: "tag-#{SecureRandom.hex(4)}@example.com", name: "Pessoa", role: "user",
                         password: "123456", password_confirmation: "123456")
    @token = SecureRandom.hex(4)
  end

  test "B4: normaliza o nome (minúsculas, sem os espaços das pontas e sem os repetidos)" do
    tag = create_tag("  Gestão \t de\n  PESSOAS #{@token.upcase}  ")

    assert_equal "gestão de pessoas #{@token}", tag.reload.name
    assert_equal tag, Tag.find_by(name: " GESTÃO   de Pessoas #{@token}")
  end

  test "B4: o nome é único sem diferenciar maiúsculas e minúsculas" do
    create_tag("ia #{@token}")
    duplicate = build_tag("  IA #{@token.upcase} ")

    assert_not duplicate.valid?
    assert_equal [ "já está em uso" ], duplicate.errors[:name]
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end

  # O índice antigo (único em name) aceitava "IA" ao lado de "ia" gravados sem passar pelo model.
  test "B4: no banco, o índice único em lower(name) barra a mesma etiqueta em outra caixa, mesmo fora do model" do
    create_tag("ia #{@token}")

    assert_raises(ActiveRecord::RecordNotUnique) { insert_without_model("IA #{@token.upcase}") }
  end

  test "B4: o nome tem no máximo 30 caracteres e não pode ficar em branco" do
    assert build_tag("x" * 30).valid?
    assert_equal [ "é muito longo (máximo: 30 caracteres)" ], build_tag("x" * 31).tap(&:valid?).errors[:name]
    assert_equal [ "não pode ficar em branco" ], build_tag(" \n ").tap(&:valid?).errors[:name]
  end

  test "B4: find_or_create_by_name devolve a existente em outra caixa ou cria uma nova" do
    existing = create_tag("vendas #{@token}")

    assert_no_difference -> { Tag.count } do
      assert_equal existing, Tag.find_or_create_by_name("  VENDAS   #{@token.upcase}", user: @user)
    end

    created = nil
    assert_difference -> { Tag.count }, 1 do
      created = Tag.find_or_create_by_name("Compras #{@token}", user: @user)
    end
    assert created.previously_new_record?
    assert_equal "compras #{@token}", created.name
    assert_equal [ @user, @user ], [ created.creator, created.updater ]

    invalid = Tag.find_or_create_by_name("", user: @user)
    assert invalid.new_record?
    assert_not_empty invalid.errors[:name]
  end

  test "B4: find_or_create_by_name acha a etiqueta antiga gravada com maiúsculas, sem criar outra" do
    insert_without_model("Legado #{@token.upcase}")

    assert_no_difference -> { Tag.count } do
      assert_equal "Legado #{@token.upcase}", Tag.find_or_create_by_name("legado #{@token}", user: @user).name
    end
  end

  # As duas corridas: a primeira busca não acha nada (a outra pessoa ainda não gravou) e, quando a gravação
  # roda, a etiqueta já existe.
  test "B4: corrida em que a validação barra (já está em uso) devolve a existente, sem 422" do
    existing = create_tag("corrida #{@token}")

    tag = first_lookup_misses(Tag) { Tag.find_or_create_by_name("CORRIDA #{@token}", user: @user) }

    assert_equal existing, tag
    assert_empty tag.errors
  end

  test "B4: corrida em que o índice único barra (RecordNotUnique) devolve a existente, mesmo numa transação de fora" do
    existing = create_tag("empate #{@token}")
    insert_skipping_validation = ->(attributes) { Tag.new(attributes).tap { |tag| tag.save!(validate: false) } }

    tag = first_lookup_misses(Tag) do
      replacing_class_method(Tag, :create, insert_skipping_validation) do
        Tag.transaction { Tag.find_or_create_by_name("EMPATE #{@token.upcase}", user: @user) }
      end
    end

    assert_equal existing, tag
    assert_equal 1, Tag.where("lower(name) = lower(?)", existing.name).count
  end

  test "T32: with_prompts_count traz a contagem de prompts de cada etiqueta, inclusive zero, numa consulta só" do
    used = create_tag("usada #{@token}")
    unused = create_tag("sem uso #{@token}")
    category = Category.create!(name: "Categoria #{@token}", creator: @user, updater: @user)
    2.times do
      Prompt.create!(title: "Prompt", description: "Descrição", content: "Conteúdo", category: category, tags: [ used ],
                     visibility: "public", is_anonymous: false, creator: @user, updater: @user)
    end

    counts = nil
    assert_queries_count(1) do
      counts = Tag.with_prompts_count.alphabetical.where(id: [ used, unused ]).to_h { |tag| [ tag, tag.prompts_count ] }
    end

    assert_equal({ unused => 0, used => 2 }, counts)
  end

  private

  def build_tag(name) = Tag.new(name: name, creator: @user, updater: @user)
  def create_tag(name) = build_tag(name).tap(&:save!)

  # Grava sem passar pelo model (sem a normalização para minúsculas), como um SQL direto ou um dado antigo. O
  # savepoint desfaz só este INSERT se o banco recusar.
  def insert_without_model(name)
    Tag.transaction(requires_new: true) do
      Tag.connection.execute(Tag.sanitize_sql_array([
        "INSERT INTO tags (name, creator_id, updater_id, created_at, updated_at) VALUES (?, ?, ?, now(), now())",
        name, @user.id, @user.id
      ]))
    end
  end
end
