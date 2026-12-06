require_relative "policy_test_case"

class UserPolicyTest < PolicyTestCase
  setup do
    @profile = create_user("user", "dono")
    add_actor(:dono_do_perfil, @profile)
  end

  # S2 (D6): a lista de usuários mostra o e-mail e o papel de todos, então é só para admin.
  test "ações sem registro: lista e cadastro de usuários" do
    assert_permissions %i[index? new? create? change_role?],
      visitante:      [ false, false, false, false ],
      comum:          [ false, false, false, false ],
      moderador:      [ false, false, false, false ],
      admin:          [ true,  true,  true,  true  ] do |role|
      UserPolicy.new(actor(role), User)
    end
  end

  test "ações sobre um perfil" do
    # change_team_role? (S3, D2): pelo perfil, só o admin escolhe o cargo nas equipes; o dono entra e sai como membro.
    assert_permissions %i[show? edit? update? team_memberships? change_team_role? avatar? destroy_avatar? destroy? change_role? view_activity?],
      visitante:      [ false, false, false, false, false, false, false, false, false, false ],
      comum:          [ true,  false, false, false, false, false, false, false, false, false ],
      moderador:      [ true,  false, false, false, false, false, false, false, false, false ],
      admin:          [ true,  true,  true,  true,  true,  false, false, true,  true,  true  ],
      dono_do_perfil: [ true,  true,  true,  true,  false, true,  true,  false, false, true  ] do |role|
      UserPolicy.new(actor(role), @profile)
    end
  end

  test "destroy?: admin exclui outro admin, mas não a si mesmo nem o usuário system" do
    admin = actor(:admin)
    targets = { outro_admin: create_user("admin", "outro-admin"), a_si_mesmo: admin, system: User.system_user }

    assert_permissions %i[destroy?],
      outro_admin: [ true  ],
      a_si_mesmo:  [ false ],
      system:      [ false ] do |target|
      UserPolicy.new(admin, targets.fetch(target))
    end
  end

  # Com "admin e não a si mesmo" sempre sobra outro admin no banco. O último admin aparece quando quem
  # pede deixou de ser admin depois de carregado (rebaixado por outra pessoa no meio da requisição).
  test "destroy?: o último admin nunca é excluído" do
    admin = actor(:admin)
    target = create_user("admin", "alvo")
    assert_equal true, UserPolicy.new(admin, target).destroy?

    User.where.not(id: target.id).update_all(role: "user")

    assert_equal false, UserPolicy.new(admin, target).destroy?
  end

  # T15: trocar a senha do system daria a alguém uma conta com todo o conteúdo herdado de contas excluídas.
  test "o usuário system não é editável por ninguém, nem pelo admin nem por ele mesmo" do
    system_user = User.system_user
    add_actor(:o_proprio_system, system_user)

    assert_permissions %i[edit? update? team_memberships? avatar? destroy_avatar? destroy?],
      comum:            [ false, false, false, false, false, false ],
      moderador:        [ false, false, false, false, false, false ],
      admin:            [ false, false, false, false, false, false ],
      o_proprio_system: [ false, false, false, false, false, false ] do |role|
      UserPolicy.new(actor(role), system_user)
    end
  end

  # S13: no próprio perfil, trocar o e-mail ou a senha pede a senha atual; admin editando outra pessoa, não.
  test "require_current_password?: só no próprio perfil, inclusive o do admin" do
    admin = actor(:admin)

    assert_permissions %i[require_current_password?],
      visitante:      [ false ],
      comum:          [ false ],
      moderador:      [ false ],
      admin:          [ false ],
      dono_do_perfil: [ true  ] do |role|
      UserPolicy.new(actor(role), @profile)
    end
    assert_equal true, UserPolicy.new(admin, admin).require_current_password?
  end

  # S9 (T16): os prompts anônimos de alguém só aparecem no perfil dele para ele mesmo. O admin vê o perfil
  # como qualquer pessoa.
  test "S9: view_anonymous_prompts?: só o dono do perfil" do
    assert_permissions %i[view_anonymous_prompts?],
      visitante:      [ false ],
      comum:          [ false ],
      moderador:      [ false ],
      admin:          [ false ],
      dono_do_perfil: [ true  ] do |role|
      UserPolicy.new(actor(role), @profile)
    end
  end

  test "admin no próprio perfil também troca o avatar" do
    admin = actor(:admin)

    assert_permissions %i[update? avatar? destroy_avatar? change_role? change_team_role? view_activity?],
      admin: [ true, true, true, true, true, true ] do
      UserPolicy.new(admin, admin)
    end
  end
end
