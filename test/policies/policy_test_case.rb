require "test_helper"

# Base dos testes de política: cada teste descreve a regra como uma tabela papel × ação.
#
#   assert_permissions %i[update? destroy?],
#     comum: [ false, false ],
#     admin: [ true,  true  ] do |papel|
#     PromptPolicy.new(actor(papel), @prompt)
#   end
#
# Os valores esperados são true/false estritos: um nil no lugar de false também falha.
class PolicyTestCase < ActiveSupport::TestCase
  private

  # Papéis globais. Papéis que dependem do registro (autor, gestor, dono do perfil) são criados
  # em cada teste e registrados com add_actor.
  def actor(role)
    actors.fetch(role)
  end

  def add_actor(role, user)
    actors[role] = user
  end

  def actors
    @actors ||= {
      visitante: nil,
      comum: create_user("user", "comum"),
      moderador: create_user("moderator", "moderador"),
      admin: create_user("admin", "admin")
    }
  end

  def create_user(role, label)
    User.create!(email: "policy-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Policy #{label}", role: role,
                 password: "123456", password_confirmation: "123456")
  end

  def create_category(creator)
    Category.create!(name: "Categoria política #{SecureRandom.hex(4)}", color: "#123456", creator: creator, updater: creator)
  end

  def create_prompt(creator)
    Prompt.create!(title: "Prompt política", description: "Descricao", content: "Conteudo", category: create_category(creator),
                   visibility: "public", is_anonymous: false, creator: creator, updater: creator)
  end

  def create_team(creator)
    Team.create!(name: "Equipe política #{SecureRandom.hex(4)}", creator: creator, updater: creator)
  end

  def assert_permissions(actions, table)
    failures = table.flat_map do |role, expected_row|
      assert_equal actions.size, expected_row.size, "linha #{role}: #{expected_row.size} valores para #{actions.size} ações"
      policy = yield(role)

      actions.zip(expected_row).filter_map do |action, expected|
        actual = policy.public_send(action)
        "#{role} #{action}: esperado #{expected}, veio #{actual.inspect}" unless actual == expected
      end
    end

    assert_empty failures, failures.join("\n")
  end
end
