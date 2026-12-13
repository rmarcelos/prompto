require "test_helper"

# B12 e B13 (D6): as páginas de equipe são abertas a qualquer logado, mas cada botão só aparece para quem
# pode usá-lo (policy). Gerenciar a equipe (gestor ou admin) não dá direito de editar o perfil dos membros,
# e o papel global "moderador" não gerencia equipe nenhuma.
class TeamPagesButtonsTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @manager = create_user("user", "gestor-#{token}")
    @member = create_user("user", "membro-#{token}")
    @other_member = create_user("user", "outro-membro-#{token}")
    # "A…" para ficar na primeira página de /teams, que é ordenada pelo nome.
    @team = Team.create!(name: "A Equipe Botões #{token}", creator: @manager, updater: @manager)
    @team.team_users.create!(user: @manager, is_group_mod: true)
    @team.team_users.create!(user: @member, is_group_mod: false)
    @team.team_users.create!(user: @other_member, is_group_mod: false)
  end

  test "B12: em teams/show, cada papel vê só os botões que pode usar" do
    viewers.each do |label, (viewer, manages)|
      sign_in viewer
      get team_path(@team)

      assert_response :success, label
      assert_select "a[href=?]", teams_path, { text: I18n.t("common.back"), count: 1 }, "#{label}: Voltar"
      assert_select "[data-delete-modal-open='delete-team-#{@team.id}']", { count: manages ? 1 : 0 }, "#{label}: Excluir equipe"
      assert_select "[data-team-members-modal-open]", { count: manages ? 1 : 0 }, "#{label}: Adicionar usuário"
      assert_select "[data-team-members-modal]", { count: manages ? 1 : 0 }, "#{label}: modal de adicionar"
      assert_select "[data-team-name-edit-open]", { count: manages ? 1 : 0 }, "#{label}: renomear"
      assert_select "form#team-name-form", { count: manages ? 1 : 0 }, "#{label}: formulário do nome"
      assert_select ".alert", { text: I18n.t("teams.show.no_permission"), count: manages ? 0 : 1 }, "#{label}: aviso"

      # Remover e trocar o papel: só quem gerencia, e nunca na linha do criador.
      assert_select ".team-members-table [data-delete-modal-open^='delete-team-membership-']", { count: manages ? 2 : 0 },
                    "#{label}: Remover"
      assert_select ".team-members-table select[name='team_user[is_group_mod]']", { count: manages ? 2 : 0 },
                    "#{label}: seletor de papel"

      # Editar leva ao formulário do perfil, que só o dono e o admin abrem (UserPolicy#update?).
      members.each do |member|
        can_edit = viewer.admin? || viewer == member
        assert_select ".team-members-table a[href=?]", user_path(member), { text: I18n.t("teams.show.view_profile"), count: 1 },
                      "#{label}: Ver perfil de #{member.name}"
        assert_select ".team-members-table a[href=?]", edit_user_path(member), { count: can_edit ? 1 : 0 },
                      "#{label}: Editar #{member.name}"
      end
      sign_out viewer
    end
  end

  # T36 (D2): quem não participa vê "Entrar no time"; quem participa vê "Sair do time", com confirmação. O criador não
  # vê nenhum dos dois: ele não sai (T1B). Os botões são só para a própria pessoa: não há campo de cargo nem de usuário.
  test "T36: Entrar no time para quem não participa e Sair do time para quem participa, menos o criador" do
    co_manager = create_user("user", "co-gestor")
    @team.team_users.create!(user: co_manager, is_group_mod: true)
    join_form = "form.button_to[action='#{team_membership_path(@team)}']"
    leave_trigger = "[data-delete-modal-open='leave-team-#{@team.id}']"

    # rótulo => [quem vê, vê "Entrar no time", vê "Sair do time"]
    {
      "de fora" => [ create_user("user", "de-fora"), true, false ],
      "membro" => [ @member, false, true ],
      "moderador global" => [ create_user("moderator", "moderador"), true, false ],
      "moderador do time" => [ co_manager, false, true ],
      "criador" => [ @manager, false, false ],
      "admin" => [ create_user("admin", "admin"), true, false ]
    }.each do |label, (viewer, can_join, can_leave)|
      sign_in viewer
      get team_path(@team)

      assert_response :success, label
      assert_select "#{join_form} button", { text: I18n.t("teams.show.join_button"), count: can_join ? 1 : 0 }, "#{label}: Entrar"
      assert_select "#{join_form} input[name$='[is_group_mod]'], #{join_form} input[name$='[user_id]']", { count: 0 }, label
      assert_select leave_trigger, { text: I18n.t("teams.show.leave_button"), count: can_leave ? 1 : 0 }, "#{label}: Sair"
      assert_select "form[action='#{team_membership_path(@team)}'] input[name='_method'][value='delete']",
                    { count: can_leave ? 1 : 0 }, "#{label}: confirmação de Sair"
      sign_out viewer
    end
  end

  test "B13: em /teams, todos veem Criar time; Editar e Excluir só para quem gerencia a equipe" do
    viewers.each do |label, (viewer, manages)|
      sign_in viewer
      get teams_path

      assert_response :success, label
      assert_select "a[href=?]", new_team_path, { text: I18n.t("teams.index.new_button"), count: 1 }, "#{label}: Criar time"
      assert_select "a[href=?]", team_path(@team), { text: I18n.t("common.show"), count: 1 }, "#{label}: Mostrar"
      assert_select "a[href=?]", team_path(@team, anchor: "team-name-form"), { count: manages ? 1 : 0 }, "#{label}: Editar"
      assert_select "[data-delete-modal-open='delete-team-#{@team.id}']", { count: manages ? 1 : 0 }, "#{label}: Excluir"
      sign_out viewer
    end
  end

  # B13: o "Criar time" do modal de times do perfil leva a /teams/new, que qualquer logado abre.
  test "B13: o modal de times do perfil oferece Criar time, e a página abre para o comum" do
    sign_in @member
    get edit_user_path(@member)

    assert_response :success
    assert_select "[data-profile-team-modal-open]", 1
    assert_select "[data-profile-team-modal] a[href=?]", new_team_path, { text: I18n.t("users.edit.team_modal.create_team"), count: 1 }

    get new_team_path
    assert_response :success
  end

  private

  def members = [ @manager, @member, @other_member ]

  # rótulo => [quem vê, se gerencia a equipe]
  def viewers
    {
      "de fora" => [ create_user("user", "de-fora"), false ],
      "membro" => [ @member, false ],
      "moderador global" => [ create_user("moderator", "moderador"), false ],
      "gestor" => [ @manager, true ],
      "admin" => [ create_user("admin", "admin"), true ]
    }
  end

  def create_user(role, label)
    User.create!(email: "team-buttons-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Team Buttons #{label}",
                 role: role, password: "123456", password_confirmation: "123456")
  end
end
