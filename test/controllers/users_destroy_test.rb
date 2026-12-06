require "test_helper"

# T12 (S1, B10): só admin exclui usuário (nunca a si mesmo, o system ou o último admin), e a
# exclusão passa a autoria do conteúdo para o usuário system em vez de estourar um 500.
# T1C: só os prompts públicos e de equipe vão para o system; os privados e os comentários são apagados.
class UsersDestroyTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze

  test "S1: usuário comum não exclui outro usuário" do
    regular = create_user("user", "comum")
    target = create_user("user", "alvo")
    sign_in regular

    assert_no_difference("User.count") do
      delete user_path(target), params: { password: PASSWORD }
    end

    assert_redirected_to user_path(target)
    assert_equal I18n.t("users.flashes.destroy.forbidden"), flash[:error]
  end

  test "S1: admin não exclui a si mesmo" do
    admin = create_user("admin", "admin")
    create_user("admin", "outro-admin") # ele não é o último admin: o bloqueio é por ser ele mesmo
    sign_in admin

    assert_no_difference("User.count") do
      delete user_path(admin), params: { password: PASSWORD }
    end

    assert_redirected_to user_path(admin)
    assert_equal I18n.t("users.flashes.destroy.forbidden"), flash[:error]
  end

  test "S1: admin não exclui o usuário system" do
    admin = create_user("admin", "admin")
    system_user = User.system_user
    sign_in admin

    assert_no_difference("User.count") do
      delete user_path(system_user), params: { password: PASSWORD }
    end

    assert_redirected_to user_path(system_user)
    assert_equal I18n.t("users.flashes.destroy.forbidden"), flash[:error]
  end

  test "B10/T1C: excluir usuário passa o prompt público para system e apaga o privado e os comentários" do
    admin = create_user("admin", "admin")
    author = create_user("user", "autor")
    prompt = create_prompt(author)
    private_prompt = create_prompt(author, visibility: "private")
    comment = Comment.create!(prompt: prompt, content: "Comentário do autor", creator: author, updater: author)
    sign_in admin

    delete user_path(author), params: { password: PASSWORD }

    assert_redirected_to users_path
    assert_equal I18n.t("users.flashes.destroy.success"), flash[:success]
    assert_not User.exists?(author.id)

    # Banco de teste sem seed: o system nasce na primeira exclusão.
    system_user = User.find_by!(email: User::SYSTEM_EMAIL)
    assert_equal [ system_user.id, system_user.id ], [ prompt.reload.creator_id, prompt.updater_id ]
    assert_not Prompt.exists?(private_prompt.id)
    assert_not Comment.exists?(comment.id)
  end

  test "T1C: o modal de exclusão diz o que é apagado e o que vai para o system" do
    admin = create_user("admin", "admin")
    target = create_user("user", "alvo")
    sign_in admin

    get users_path

    assert_response :success
    description = I18n.t("users.index.delete_description", resource_name: I18n.t("users.resource_name_with_name", name: target.name))
    assert_select "#delete-user-#{target.id} p.app-confirmation-modal-content", text: description
  end

  test "admin confirma a própria senha antes de excluir" do
    admin = create_user("admin", "admin")
    target = create_user("user", "alvo")
    sign_in admin

    assert_no_difference("User.count") do
      delete user_path(target), params: { password: "senha-errada" }
    end

    assert_redirected_to user_path(target)
    assert_equal I18n.t("users.flashes.destroy.invalid_password"), flash[:error]
  end

  test "/users mostra Excluir só para quem o admin pode excluir" do
    admin = create_user("admin", "admin")
    target = create_user("user", "alvo")
    system_user = User.system_user
    sign_in admin

    get users_path

    assert_response :success
    assert_select "form[action='#{user_path(target)}'] input[name='_method'][value='delete']", 1
    assert_select "form[action='#{user_path(admin)}']", 0
    assert_select "form[action='#{user_path(system_user)}']", 0
  end

  # O botão Excluir só existe na lista de usuários, e a lista é só para admin (T13, S2): comum e moderador
  # nem chegam a ela. Mesmo forjando o DELETE, a exclusão é barrada (primeiro teste deste arquivo).
  test "quem não é admin não vê Excluir: é redirecionado de /users" do
    [ create_user("user", "comum"), create_user("moderator", "moderador") ].each do |viewer|
      sign_in viewer

      get users_path

      assert_redirected_to root_path
      assert_equal I18n.t("flashes.forbidden"), flash[:error]
      sign_out viewer
    end
  end

  # A política só vê o estado de quando a requisição começou. Se outro admin for excluído no meio do
  # caminho, o serviço recusa (último admin), e a resposta é o aviso de sem permissão, não um 500.
  test "recusa do serviço no meio do caminho vira o aviso de sem permissão" do
    admin = create_user("admin", "admin")
    target = create_user("admin", "alvo")
    sign_in admin

    with_deletion_refused do
      assert_no_difference("User.count") do
        delete user_path(target), params: { password: PASSWORD }
      end
    end

    assert_redirected_to user_path(target)
    assert_equal I18n.t("users.flashes.destroy.forbidden"), flash[:error]
  end

  private

  # Simula a recusa sem depender de duas requisições simultâneas (o minitest 6 não traz stub).
  def with_deletion_refused
    original_call = Users::Deletion.instance_method(:call)
    Users::Deletion.define_method(:call) { raise Users::Deletion::NotAllowed, "o último admin não pode ser excluído" }
    yield
  ensure
    Users::Deletion.define_method(:call, original_call)
  end

  def create_user(role, label)
    User.create!(email: "users-destroy-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Users Destroy #{label}",
                 role: role, password: PASSWORD, password_confirmation: PASSWORD)
  end

  def create_prompt(creator, visibility: "public")
    category = Category.create!(name: "Categoria exclusão #{SecureRandom.hex(4)}", color: "#123456", creator: creator, updater: creator)
    Prompt.create!(title: "Prompt de quem sai", description: "Descricao", content: "Conteudo", category: category,
                   visibility: visibility, is_anonymous: false, creator: creator, updater: creator)
  end
end
