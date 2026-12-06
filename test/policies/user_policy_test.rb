require_relative "policy_test_case"

class UserPolicyTest < PolicyTestCase
  setup do
    @profile = create_user("user", "dono")
    add_actor(:dono_do_perfil, @profile)
  end

  test "ações sem registro: lista e cadastro de usuários" do
    assert_permissions %i[index? new? create? change_role?],
      visitante:      [ false, false, false, false ],
      comum:          [ true,  false, false, false ],
      moderador:      [ true,  false, false, false ],
      admin:          [ true,  true,  true,  true  ] do |role|
      UserPolicy.new(actor(role), User)
    end
  end

  test "ações sobre um perfil" do
    assert_permissions %i[show? edit? update? team_memberships? avatar? destroy_avatar? destroy? change_role? view_activity?],
      visitante:      [ false, false, false, false, false, false, false, false, false ],
      comum:          [ true,  false, false, false, false, false, true,  false, false ],
      moderador:      [ true,  false, false, false, false, false, true,  false, false ],
      admin:          [ true,  true,  true,  true,  false, false, true,  true,  true  ],
      dono_do_perfil: [ true,  true,  true,  true,  true,  true,  true,  false, true  ] do |role|
      UserPolicy.new(actor(role), @profile)
    end
  end

  test "admin no próprio perfil também troca o avatar" do
    admin = actor(:admin)

    assert_permissions %i[update? avatar? destroy_avatar? change_role? view_activity?],
      admin: [ true, true, true, true, true ] do
      UserPolicy.new(admin, admin)
    end
  end
end
