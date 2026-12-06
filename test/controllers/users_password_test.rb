require "test_helper"

# T15 (S5, S6, S13): senhas. O formulário usa campos de senha, a tela de erro não mostra depuração e,
# no próprio perfil, trocar o e-mail ou a senha pede a senha atual (admin editando outra pessoa, não).
# O usuário system (dono do conteúdo de contas excluídas) não é editável por ninguém.
class UsersPasswordTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze
  NEW_PASSWORD = "nova-senha-123".freeze

  test "S13: trocar a própria senha sem a senha atual falha" do
    owner = create_user("user", "dono")
    sign_in owner

    patch user_path(owner), params: { user: { password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }

    assert_response :unprocessable_entity
    assert owner.reload.valid_password?(PASSWORD)
    assert_not owner.valid_password?(NEW_PASSWORD)
    assert_includes response.body, current_password_error(:blank)
  end

  test "S13: trocar a própria senha com a senha atual errada falha" do
    owner = create_user("user", "dono")
    sign_in owner

    patch user_path(owner), params: {
      user: { current_password: "senha-errada", password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD }
    }

    assert_response :unprocessable_entity
    assert owner.reload.valid_password?(PASSWORD)
    assert_includes response.body, current_password_error(:invalid)
  end

  test "S13: trocar o próprio e-mail sem a senha atual falha" do
    owner = create_user("user", "dono")
    original_email = owner.email
    sign_in owner

    patch user_path(owner), params: { user: { email: "trocado-#{SecureRandom.hex(4)}@example.com", current_password: "" } }

    assert_response :unprocessable_entity
    assert_equal original_email, owner.reload.email
    assert_includes response.body, current_password_error(:blank)
  end

  test "S13: com a senha atual, troca o próprio e-mail e a senha e continua conectado" do
    owner = create_user("user", "dono")
    new_email = "trocado-#{SecureRandom.hex(4)}@example.com"
    sign_in owner

    patch user_path(owner), params: {
      user: { current_password: PASSWORD, email: new_email, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD }
    }

    assert_redirected_to user_path(owner)
    owner.reload
    assert_equal new_email, owner.email
    assert owner.valid_password?(NEW_PASSWORD)

    # O Devise guarda na sessão um pedaço do hash da senha: sem renovar a sessão, a pessoa sairia na
    # próxima página.
    follow_redirect!
    assert_response :success
  end

  test "S13: admin também confirma a senha atual no próprio perfil" do
    admin = create_user("admin", "admin")
    sign_in admin

    patch user_path(admin), params: { user: { password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }

    assert_response :unprocessable_entity
    assert admin.reload.valid_password?(PASSWORD)
  end

  test "S13: admin troca a senha e o e-mail de outra pessoa sem a senha atual" do
    admin = create_user("admin", "admin")
    target = create_user("user", "alvo")
    new_email = "trocado-#{SecureRandom.hex(4)}@example.com"
    sign_in admin

    patch user_path(target), params: { user: { email: new_email, password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }

    assert_redirected_to user_path(target)
    target.reload
    assert_equal new_email, target.email
    assert target.valid_password?(NEW_PASSWORD)
  end

  # O formulário sempre envia o e-mail (e a senha em branco). Mudar só o nome, ou mandar o mesmo e-mail
  # com outra caixa ou espaços (o model normaliza), não pede a senha atual nem troca a senha.
  test "mudar só o nome não pede a senha atual, e a senha em branco mantém a atual" do
    owner = create_user("user", "dono")
    sign_in owner

    patch user_path(owner), params: {
      user: { name: "Nome Novo", email: " #{owner.email.upcase} ", current_password: "", password: "", password_confirmation: "" }
    }

    assert_redirected_to user_path(owner)
    owner.reload
    assert_equal "Nome Novo", owner.name
    assert owner.valid_password?(PASSWORD)
  end

  test "S5: o formulário usa input type=password" do
    owner = create_user("user", "dono")
    sign_in owner

    get edit_user_path(owner)

    assert_response :success
    form = Nokogiri::HTML5(response.body).at_css("form[action='#{user_path(owner)}']")
    assert_password_input form, "user[password]", "new-password"
    assert_password_input form, "user[password_confirmation]", "new-password"
    assert_password_input form, "user[current_password]", "current-password"
  end

  test "S13/S5: o campo Senha atual só aparece no próprio perfil" do
    admin = create_user("admin", "admin")
    target = create_user("user", "alvo")
    sign_in admin

    get edit_user_path(target)
    form = Nokogiri::HTML5(response.body).at_css("form[action='#{user_path(target)}']")
    assert_password_input form, "user[password]", "new-password"
    assert_password_input form, "user[password_confirmation]", "new-password"
    assert_nil form.at_css("input[name='user[current_password]']")

    get new_user_path
    form = Nokogiri::HTML5(response.body).at_css("form[action='#{users_path}']")
    assert_password_input form, "user[password]", "new-password"
    assert_password_input form, "user[password_confirmation]", "new-password"
    assert_nil form.at_css("input[name='user[current_password]']")
  end

  test "S6: a tela de erro não mostra a depuração dos erros de senha" do
    sign_in create_user("admin", "admin")
    attributes = { name: "Novo", email: "novo-#{SecureRandom.hex(4)}@example.com", role: "user",
                   password: PASSWORD, password_confirmation: "outra-senha" }

    assert_no_difference("User.count") do
      post users_path, params: { user: attributes }
    end

    # A lista de erros continua.
    User.new(attributes).tap(&:valid?).errors.full_messages.each do |message|
      assert_includes response.body, ERB::Util.html_escape(message)
    end
    assert_no_match(/Depura|Debug/i, response.body)
    # O bloco removido rotulava e mostrava errors[:password].inspect e errors[:password_confirmation].inspect.
    assert_no_match(/Erros de (confirmação de )?senha/i, response.body)
    assert_not_includes response.body, "[&quot;" # Array#inspect escapado
  end

  test "S5: a senha do modal de exclusão de usuário usa autocomplete current-password" do
    admin = create_user("admin", "admin")
    target = create_user("user", "alvo")
    sign_in admin

    get users_path

    assert_response :success
    form = Nokogiri::HTML5(response.body).at_css("form[action='#{user_path(target)}']")
    assert form, "formulário de exclusão não encontrado"
    assert_password_input form, "password", "current-password"
  end

  test "S13: o erro da senha atual aparece na edição do perfil" do
    owner = create_user("user", "dono")
    sign_in owner

    patch user_path(owner), params: { user: { password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }

    assert_select "li", text: "#{User.human_attribute_name(:current_password)} #{I18n.t('activerecord.errors.models.user.attributes.current_password.blank')}"
    assert_no_match(/Depura|Debug/i, response.body)
  end

  test "o usuário system não é editável, nem pelo admin" do
    admin = create_user("admin", "admin")
    system_user = User.system_user
    sign_in admin

    get edit_user_path(system_user)
    assert_redirected_to user_path(system_user)
    assert_equal I18n.t("users.flashes.update.forbidden"), flash[:error]

    patch user_path(system_user), params: { user: { password: NEW_PASSWORD, password_confirmation: NEW_PASSWORD } }
    assert_redirected_to user_path(system_user)
    assert_not system_user.reload.valid_password?(NEW_PASSWORD)
  end

  test "/users não mostra Editar para o usuário system" do
    admin = create_user("admin", "admin")
    system_user = User.system_user
    other = create_user("user", "outro")
    sign_in admin

    get users_path

    assert_response :success
    assert_select "a[href='#{user_path(system_user)}']", minimum: 1 # continua listado, com Ver
    assert_select "a[href='#{edit_user_path(system_user)}']", 0
    assert_select "a[href='#{edit_user_path(other)}']", 1
  end

  private

  def create_user(role, label)
    User.create!(email: "users-password-#{label}-#{SecureRandom.hex(4)}@example.com", name: "Users Password #{label}",
                 role: role, password: PASSWORD, password_confirmation: PASSWORD)
  end

  def current_password_error(type)
    ERB::Util.html_escape(
      "#{User.human_attribute_name(:current_password)} #{I18n.t("activerecord.errors.models.user.attributes.current_password.#{type}")}"
    )
  end

  def assert_password_input(form, name, autocomplete)
    input = form.at_css("input[name='#{name}']")
    assert input, "campo #{name} não encontrado"
    assert_equal "password", input["type"], "#{name} deve ser type=password"
    assert_equal autocomplete, input["autocomplete"], "#{name} deve ter autocomplete=#{autocomplete}"
    assert_nil input["value"], "#{name} não deve trazer valor preenchido"
  end
end
