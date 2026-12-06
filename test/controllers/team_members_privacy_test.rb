require "test_helper"

# T13 (S11, B12, D6): /teams/:id é aberto a qualquer logado, mas os e-mails dos membros só aparecem para
# quem gerencia a equipe (gestor e admin), e cada botão de membro só aparece para quem pode usá-lo.
class TeamMembersPrivacyTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @manager = create_user("user", "gestor-#{token}")
    @member = create_user("user", "membro-#{token}")
    @other_member = create_user("user", "outro-membro-#{token}")
    @team = Team.create!(name: "Equipe Privacidade #{token}", creator: @manager, updater: @manager)
    @team.team_users.create!(user: @manager, is_group_mod: true)
    @team.team_users.create!(user: @member, is_group_mod: false)
    @team.team_users.create!(user: @other_member, is_group_mod: false)
  end

  test "S11: membro comum não vê e-mails da equipe" do
    viewers = { "membro" => @member, "de fora" => create_user("user", "de-fora"), "moderador" => create_user("moderator", "moderador") }

    viewers.each do |label, viewer|
      sign_in viewer
      get team_path(@team)

      assert_response :success, label
      assert_includes response.body, @other_member.name, label
      assert_select ".team-members-table th", text: I18n.t("teams.show.email_column"), count: 0
      members.each { |user| assert_not_includes response.body, user.email, "#{label} viu #{user.email}" }
      sign_out viewer
    end
  end

  test "gestor da equipe e admin veem os e-mails" do
    { "gestor" => @manager, "admin" => create_user("admin", "admin") }.each do |label, viewer|
      sign_in viewer
      get team_path(@team)

      assert_response :success, label
      assert_select ".team-members-table th", text: I18n.t("teams.show.email_column"), count: 1
      members.each { |user| assert_includes response.body, user.email, "#{label} não viu #{user.email}" }
      sign_out viewer
    end
  end

  # B12: o "Editar" de cada membro leva ao formulário do perfil, que só o dono e o admin abrem.
  test "B12: Editar de membro só aparece para quem pode editar aquele perfil" do
    sign_in @member
    get team_path(@team)
    assert_select ".team-members-table a[href='#{edit_user_path(@member)}']", 1
    assert_select ".team-members-table a[href='#{edit_user_path(@other_member)}']", 0
    assert_select ".team-members-table a[href='#{edit_user_path(@manager)}']", 0
    sign_out @member

    # Gerenciar a equipe não dá direito de editar o perfil dos membros.
    sign_in @manager
    get team_path(@team)
    assert_select ".team-members-table a[href='#{edit_user_path(@manager)}']", 1
    assert_select ".team-members-table a[href='#{edit_user_path(@member)}']", 0
    sign_out @manager

    sign_in create_user("admin", "admin")
    get team_path(@team)
    members.each { |user| assert_select ".team-members-table a[href='#{edit_user_path(user)}']", 1 }
  end

  # D6: sem botões que a pessoa não pode usar (antes aparecia um "Remover" desabilitado em cada linha).
  test "quem não gerencia a equipe não vê o botão Remover" do
    sign_in @member
    get team_path(@team)

    assert_response :success
    assert_select ".team-members-table button", text: I18n.t("teams.memberships.remove_button"), count: 0
    assert_select ".team-members-table select[name='team_user[is_group_mod]']", 0
  end

  # O gestor da equipe (que é o criador) e o admin continuam com "Remover" e o seletor de papel em cada
  # membro, menos na linha do criador, que não pode ser removido nem rebaixado.
  test "gestor e admin veem Remover e o seletor de papel nos membros, menos no criador" do
    { "gestor" => @manager, "admin" => create_user("admin", "admin") }.each do |label, viewer|
      sign_in viewer
      get team_path(@team)

      assert_response :success, label
      assert_select ".team-members-table button", text: I18n.t("teams.memberships.remove_button"), count: 2
      [ @member, @other_member ].each do |user|
        assert_select ".team-members-table [data-delete-modal-open='delete-team-membership-#{@team.id}-#{user.id}']", 1
        assert_select ".team-members-table form[action='#{team_team_user_path(@team, user)}'] select[name='team_user[is_group_mod]']", 1
      end
      assert_select ".team-members-table [data-delete-modal-open='delete-team-membership-#{@team.id}-#{@manager.id}']", 0
      assert_select ".team-members-table form[action='#{team_team_user_path(@team, @manager)}'] select", 0
      sign_out viewer
    end
  end

  private

  def members = [ @manager, @member, @other_member ]

  def create_user(role, label)
    User.create!(email: "team-privacy-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Team Privacy #{label}",
                 role: role, password: "123456", password_confirmation: "123456")
  end
end
