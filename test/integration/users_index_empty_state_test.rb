require "test_helper"

# B15: o estado vazio de /users mostrava "Buscar usuário", o placeholder de uma busca que a página não
# tem. Pelo navegador ele não aparece (só o admin abre /users, e ele mesmo está na lista), então o teste
# renderiza a view com a lista vazia.
class UsersIndexEmptyStateTest < ActionView::TestCase
  helper_method :policy

  setup do
    @admin = User.create!(email: "b15-vazio-#{SecureRandom.hex(4)}@example.com", name: "B15 Vazio", role: "admin",
                          password: "123456", password_confirmation: "123456")
  end

  test "B15: o estado vazio de /users tem texto próprio" do
    @users = User.none
    @users_pagination = { current_page: 1, per_page: 10, total_count: 0, total_pages: 1 }

    render template: "users/index"

    assert_select ".alert strong", text: "Nenhum usuário cadastrado"
    assert_select ".alert div", text: "Cadastre um usuário para dar acesso ao Prompto."
    assert_no_match(/Buscar usuário/, rendered)
    assert_no_match(/translation missing/i, rendered)
    assert_select "table", 0
  end

  private

  # O mesmo que Authorization#policy, com o admin logado.
  def policy(record)
    "#{record.is_a?(Class) ? record : record.class}Policy".constantize.new(@admin, record)
  end
end
