require "test_helper"

# B15: /users mostrava o papel cru ("admin", "moderator", "user"). O nome vem de
# activerecord.attributes.user/role.*, as mesmas chaves que o formulário de usuário usa.
class UsersIndexPageTest < ActionDispatch::IntegrationTest
  ROLE_LABELS = { "admin" => "Administrador", "moderator" => "Moderador", "user" => "Usuário" }.freeze

  test "B15: /users mostra o papel traduzido" do
    admin = create_user("admin")
    listed = { "admin" => admin, "moderator" => create_user("moderator"), "user" => create_user("user") }
    sign_in admin

    get users_path

    assert_response :success
    listed.each do |role, user|
      row = css_select("tbody tr").find { |tr| tr.at_css("a[href='#{user_path(user)}']") }
      assert row, "linha de #{user.name} em /users"
      assert_equal ROLE_LABELS.fetch(role), row.css("td")[2].text.strip, "papel de #{user.name}"
    end
    assert_select "tbody td", { text: /\A(admin|moderator|user)\z/, count: 0 }, "papel cru na lista"
  end

  test "B15: o formulário de usuário lista os papéis com os mesmos nomes" do
    sign_in create_user("admin")

    get new_user_path

    assert_response :success
    ROLE_LABELS.each do |role, label|
      assert_select "select[name='user[role]'] option[value=?]", role, text: label
    end
  end

  private

  def create_user(role)
    User.create!(email: "b15-#{role}-#{SecureRandom.hex(4)}@example.com", name: "B15 #{role} #{SecureRandom.hex(2)}", role: role,
                 password: "123456", password_confirmation: "123456")
  end
end
