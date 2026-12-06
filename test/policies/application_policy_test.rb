require_relative "policy_test_case"

class ApplicationPolicyTest < PolicyTestCase
  test "nega tudo por padrão, inclusive para admin" do
    assert_permissions %i[index? show? new? create? edit? update? destroy?],
      visitante: [ false, false, false, false, false, false, false ],
      comum:     [ false, false, false, false, false, false, false ],
      moderador: [ false, false, false, false, false, false, false ],
      admin:     [ false, false, false, false, false, false, false ] do |role|
      ApplicationPolicy.new(actor(role), Object.new)
    end
  end
end
