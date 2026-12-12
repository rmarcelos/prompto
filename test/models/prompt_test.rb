require "test_helper"

class PromptTest < ActiveSupport::TestCase
  test "invalid when visibility is team without associated teams" do
    creator = User.create!(
      email: "prompt-test-creator@example.com",
      name: "Prompt Test Creator",
      role: "admin",
      password: "123456",
      password_confirmation: "123456"
    )

    category = Category.create!(
      name: "Categoria Prompt Test #{SecureRandom.hex(4)}",
      color: "#123456",
      creator: creator,
      updater: creator
    )

    prompt = Prompt.new(
      title: "Prompt sem equipe",
      description: "Descricao valida para teste",
      content: "Conteudo valido para teste",
      category: category,
      visibility: "team",
      is_anonymous: false,
      creator: creator,
      updater: creator
    )

    prompt.selected_team_ids_for_validation = []

    assert_not prompt.valid?
    assert_includes prompt.errors[:teams], "devem incluir ao menos uma equipe quando a visibilidade for equipe"
  end

  test "valid when visibility is team with associated team" do
    creator = User.create!(
      email: "prompt-test-member@example.com",
      name: "Prompt Test Member",
      role: "admin",
      password: "123456",
      password_confirmation: "123456"
    )

    category = Category.create!(
      name: "Categoria Prompt Team #{SecureRandom.hex(4)}",
      color: "#654321",
      creator: creator,
      updater: creator
    )

    team = Team.create!(
      name: "Equipe Prompt Test #{SecureRandom.hex(4)}",
      creator: creator,
      updater: creator
    )

    prompt = Prompt.new(
      title: "Prompt com equipe",
      description: "Descricao valida para teste com equipe",
      content: "Conteudo valido para teste com equipe",
      category: category,
      visibility: "team",
      is_anonymous: false,
      creator: creator,
      updater: creator
    )

    prompt.prompt_teams.build(team: team, creator: creator)

    assert prompt.valid?
  end

  test "invalid when persisted prompt with existing team is updated to team visibility without selected teams" do
    creator = User.create!(
      email: "prompt-test-updated@example.com",
      name: "Prompt Test Updated",
      role: "admin",
      password: "123456",
      password_confirmation: "123456"
    )

    category = Category.create!(
      name: "Categoria Prompt Persisted #{SecureRandom.hex(4)}",
      color: "#abcdef",
      creator: creator,
      updater: creator
    )

    team = Team.create!(
      name: "Equipe Prompt Persisted #{SecureRandom.hex(4)}",
      creator: creator,
      updater: creator
    )

    prompt = Prompt.create!(
      title: "Prompt persistido com equipe",
      description: "Descricao valida para prompt persistido",
      content: "Conteudo valido para prompt persistido",
      category: category,
      visibility: "team",
      is_anonymous: false,
      creator: creator,
      updater: creator,
      selected_team_ids_for_validation: [team.id]
    )
    prompt.prompt_teams.create!(team: team, creator: creator)

    prompt.selected_team_ids_for_validation = []

    assert_not prompt.valid?
    assert_includes prompt.errors[:teams], "devem incluir ao menos uma equipe quando a visibilidade for equipe"
  end

  test "S8: o comentário fixado precisa ser do próprio prompt" do
    creator = User.create!(email: "prompt-test-pinned-#{SecureRandom.hex(4)}@example.com", name: "Prompt Test Pinned",
                           role: "user", password: "123456", password_confirmation: "123456")
    category = Category.create!(name: "Categoria Pinned #{SecureRandom.hex(4)}", color: "#123456", creator: creator, updater: creator)
    prompt, other_prompt = 2.times.map do |index|
      Prompt.create!(title: "Prompt pinned #{index}", description: "Descricao", content: "Conteudo", category: category,
                     visibility: "public", is_anonymous: false, creator: creator, updater: creator)
    end
    own_comment = Comment.create!(prompt: prompt, content: "Do próprio prompt", creator: creator, updater: creator)
    foreign_comment = Comment.create!(prompt: other_prompt, content: "De outro prompt", creator: creator, updater: creator)

    prompt.pinned_comment = foreign_comment
    assert_not prompt.valid?
    assert prompt.errors.added?(:pinned_comment, :invalid)

    prompt.pinned_comment_id = Comment.maximum(:id) + 1 # inexistente: erro de validação, não de FK
    assert_not prompt.valid?
    assert prompt.errors.added?(:pinned_comment, :invalid)

    new_prompt = Prompt.new(pinned_comment: own_comment) # ainda não tem comentários
    new_prompt.valid?
    assert new_prompt.errors.added?(:pinned_comment, :invalid)

    prompt.pinned_comment = own_comment
    assert prompt.valid?
  end

  # B4 (T31): o editor tira o limite de data-max-tags (Prompt::MAX_TAGS), e o servidor continua sendo quem decide.
  test "B4: o prompt aceita até Prompt::MAX_TAGS etiquetas e recusa a seguinte" do
    token = SecureRandom.hex(4)
    creator = User.create!(email: "prompt-test-tags-#{token}@example.com", name: "Prompt Test Tags",
                           role: "user", password: "123456", password_confirmation: "123456")
    category = Category.create!(name: "Categoria Tags #{token}", creator: creator, updater: creator)
    tags = Array.new(Prompt::MAX_TAGS + 1) { |index| Tag.create!(name: "limite-#{token}-#{index}", creator: creator, updater: creator) }
    prompt = Prompt.new(title: "Prompt com tags", description: "Descricao", content: "Conteudo", category: category,
                        visibility: "public", is_anonymous: false, creator: creator, updater: creator,
                        tags: tags.first(Prompt::MAX_TAGS))

    assert prompt.valid?, prompt.errors.full_messages.to_sentence

    prompt.tags = tags
    assert_not prompt.valid?
    assert_equal [ "permitem no máximo #{Prompt::MAX_TAGS} associações" ], prompt.errors[:tags]
  end
end
