require "test_helper"

# B17: o perfil pagina a lista da aba aberta (criados, favoritados ou comentários), 10 por página, com o
# mesmo `paginate_scope` e o mesmo `shared/_pagination` de /prompts. Os números do perfil e o total da aba
# continuam sobre tudo, e a página não muda o que cada pessoa pode ver (T16, S9).
class UserProfilePaginationTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @author = create_user("user", "autor-b17-#{token}", "Autor B17 #{token}")
    @visitor = create_user("user", "visitante-b17-#{token}", "Visitante B17 #{token}")
    @category = Category.create!(name: "Categoria B17 #{token}", color: "#123456", creator: @author, updater: @author)
  end

  test "B17: com 11 prompts, a 1ª página do perfil mostra 10 e a 2ª mostra o resto" do
    prompts = create_prompts(11)
    sign_in @author

    get user_path(@author)
    assert_response :success
    first_page = card_titles

    get user_path(@author, page: 2)
    assert_response :success
    second_page = card_titles

    assert_equal 10, first_page.size
    assert_equal 1, second_page.size
    # Do mais novo para o mais antigo, sem repetir nem pular nenhum entre as páginas.
    assert_equal prompts.reverse.map(&:title), first_page + second_page
  end

  test "B17: quem não é dono pagina só os prompts que pode ver, sem privado nem anônimo" do
    prompts = create_prompts(11)
    # Os mais novos: se vazassem, abririam a 1ª página.
    hidden_titles = [
      create_prompt("Privado B17", visibility: "private"),
      create_prompt("Anônimo B17", anonymous: true)
    ].map(&:title)
    sign_in @visitor

    pages = [ 1, 2 ].map do |page|
      get user_path(@author, page: page)
      assert_response :success
      assert_equal "11 prompts", count_badge, "página #{page}"
      hidden_titles.each { |title| assert_not_includes response.body, title, "página #{page}" }
      card_titles
    end

    assert_equal [ 10, 1 ], pages.map(&:size)
    assert_equal prompts.reverse.map(&:title), pages.flatten
  end

  test "B17: os links de página aparecem e preservam a aba e os filtros" do
    create_prompts(11).each { |prompt| Favorite.create!(user: @visitor, prompt: prompt) }
    filters = { scope: "favorited", query: "Paginado", search_in: "title", category_id: @category.id }
    sign_in @visitor

    get user_path(@visitor, filters)
    assert_response :success
    assert_select "article.custom-card", 10

    page_links = css_select("nav.app-pagination-nav a.page-link")
    assert_not_empty page_links
    page_links.each { |link| assert_includes link["href"], "scope=favorited", link.text.strip }
    second_page_link = page_links.find { |link| link.text.strip == "2" }
    assert_equal user_path(@visitor, filters.merge(page: 2)), second_page_link["href"]

    get second_page_link["href"]
    assert_response :success
    assert_select "article.custom-card", 1
    assert_select "nav.app-pagination-nav .page-item.active", text: "2"
    assert_select "a.prompt-filter-link--scope.is-active .bi-bookmark-heart"
    assert_select "input[name=query][value=?]", "Paginado"
    # Trocar de aba abre a outra lista na 1ª página.
    css_select("a.prompt-filter-link--scope").each { |link| assert_not_includes link["href"], "page=" }
  end

  test "B17: a aba de comentários também pagina, 10 por página" do
    # Um comentário por pessoa em cada prompt: um prompt para cada comentário.
    create_prompts(11).each_with_index do |prompt, index|
      Comment.create!(prompt: prompt, creator: @visitor, updater: @visitor, content: "Comentário B17 #{index}",
                      created_at: prompt.created_at)
    end
    sign_in @visitor

    get user_path(@visitor, scope: "commented")
    assert_response :success
    assert_select "article.profile-comment-card", 10
    assert_equal "11 comentários", count_badge
    assert_select "nav.app-pagination-nav a.page-link[href=?]", user_path(@visitor, scope: "commented", page: 2)

    get user_path(@visitor, scope: "commented", page: 2)
    assert_response :success
    assert_select "article.profile-comment-card", 1
    assert_includes response.body, "Comentário B17 0"
  end

  test "B17: a aba Comentários sem comentário ativo mostra o estado vazio" do
    prompt = create_prompt("Comentado e excluído B17")
    Comment.create!(prompt: prompt, creator: @visitor, updater: @visitor, content: "Comentário excluído B17",
                    deleted_at: Time.current)
    sign_in @visitor

    get user_path(@visitor, scope: "commented")
    assert_response :success
    # Antes, a aba caía nos prompts em que a pessoa comentou, com o selo "0 comentários".
    assert_select ".empty-state"
    assert_select "article.custom-card", 0
    assert_select "nav.app-pagination-nav", 0
    assert_equal "0 comentários", count_badge
    assert_not_includes response.body, prompt.title
  end

  test "B17: os números do perfil e o total da aba são os mesmos na página 1 e na 2" do
    prompts = create_prompts(11)
    prompts.first(3).each { |prompt| Favorite.create!(user: @visitor, prompt: prompt) }
    prompts.last(2).each { |prompt| PromptUsage.create!(user: @visitor, prompt: prompt) }
    sign_in @visitor

    pages = [ 1, 2 ].map do |page|
      get user_path(@author, page: page)
      assert_response :success
      { cards: card_titles.size, stats: profile_stats, badge: count_badge }
    end

    # A lista muda de uma página para a outra...
    assert_equal [ 10, 1 ], pages.pluck(:cards)
    # ...e os números (prompts, curtidas e usos) e o total da aba, não.
    pages.each do |page|
      assert_equal %w[11 3 2], page[:stats]
      assert_equal "11 prompts", page[:badge]
    end
  end

  test "B17: página fora do intervalo não dá erro" do
    create_prompts(11)
    sign_in @author

    # Como em /prompts: além da última abre a última; zero, negativa ou texto abre a 1ª.
    { "999" => 1, "0" => 10, "-3" => 10, "abc" => 10 }.each do |page, cards|
      get user_path(@author, page: page)
      assert_response :success, "page=#{page}"
      assert_select "article.custom-card", cards, "page=#{page}"
    end

    get user_path(@author, page: 999)
    assert_select "nav.app-pagination-nav .page-item.active", text: "2"

    # Perfil sem nada na aba: estado vazio, sem paginação.
    get user_path(@visitor, page: 3)
    assert_response :success
    assert_select ".empty-state"
    assert_select "nav.app-pagination-nav", 0
  end

  test "B17: os links de página do perfil levam só a aba e os filtros, nenhum outro parâmetro da URL" do
    create_prompts(11)
    sign_in @author

    get user_path(@author), params: { search_in: "title", host: "outro.example", extra: "1" }
    assert_response :success

    page_links = css_select("nav.app-pagination-nav a.page-link")
    assert_not_empty page_links
    page_links.each do |link|
      assert link["href"].start_with?(user_path(@author)), link["href"]
      assert_includes link["href"], "search_in=title"
      assert_not_includes link["href"], "outro.example"
      assert_not_includes link["href"], "extra="
    end
  end

  private

  def card_titles = css_select("article.custom-card .card-title-link").map { |node| node.text.strip }

  def profile_stats = css_select(".profile-stat strong").map { |node| node.text.strip }

  def count_badge = css_select("span.badge.rounded-pill").first.text.squish

  def create_user(role, handle, name)
    User.create!(email: "#{handle}@empresa.example", name: name, role: role, password: "123456", password_confirmation: "123456")
  end

  # Um minuto entre um e outro, do mais antigo para o mais novo.
  def create_prompts(count)
    Array.new(count) do |index|
      create_prompt(format("Paginado B17 %02d", index + 1), created_at: (count - index).minutes.ago)
    end
  end

  def create_prompt(title, visibility: "public", anonymous: false, created_at: Time.current)
    Prompt.create!(title: title, description: "Descricao", content: "Conteudo", category: @category, visibility: visibility,
                   is_anonymous: anonymous, creator: @author, updater: @author, created_at: created_at)
  end
end
