require "test_helper"

# T3A: /prompts, /users e /teams passam a query string para shared/_pagination. Com url_for, chaves como
# host, protocol, script_name ou user/password viravam opções e os links de página levavam para outro
# domínio (ou para `javascript:`). Os links agora são só o caminho da lista, com os filtros e a página.
class PaginationLinksTest < ActionDispatch::IntegrationTest
  ATTACK_PARAMS = { host: "outro.example", protocol: "javascript", page: 1 }.freeze

  # Cada chave que o url_for lê como opção, sozinha ou com host. Antes da T3A, quase todas mudavam o link de
  # página, e `_recall` e `tld_length` davam erro 500. `protocol`, `port` e `only_path` sozinhos não mudavam:
  # ficam para proteger a lista de chaves descartadas.
  RESERVED_PROBES = [
    { host: "outro.example" },
    { host: "outro.example", protocol: "javascript" },
    { host: "x%0Aalert(document.domain)//", protocol: "javascript" },
    { host: "outro.example", port: "8443" },
    { host: "a.b", subdomain: "evil", domain: "outro.example" },
    { host: "a.b.outro.example", subdomain: "x", tld_length: "0" },
    { host: "outro.example", only_path: "false" },
    { host: "outro.example", user: "u", password: "p" },
    { protocol: "javascript" },
    { port: "8443" },
    { only_path: "false" },
    { script_name: "//outro.example" },
    { original_script_name: "//outro.example" },
    { anchor: "x" },
    { trailing_slash: "1" },
    { params: { injetado: "1" } },
    { controller: "users", action: "new" },
    { action: "new" },
    { format: "html" },
    { use_route: "new_user" },
    { _recall: { controller: "users", action: "new" } }
  ].freeze

  setup do
    @token = SecureRandom.hex(4)
    @admin = create_user("admin", "admin")
    @category = Category.create!(name: "Categoria T3A #{@token}", color: "#123456", creator: @admin, updater: @admin)
  end

  test "T3A: /prompts — links de página só com o caminho, sem outro.example, com busca, categoria e escopo" do
    11.times { |index| create_prompt(format("Paginado T3A %02d", index + 1)) }
    filters = { query: "Paginado T3A", search_in: "title", category_id: @category.id.to_s, order_by: "recent",
                ranking_period: "monthly", scope: "created" }
    sign_in @admin

    get prompts_path, params: ATTACK_PARAMS.merge(filters)

    assert_response :success
    assert_page_links_safe prompts_path, filters
    follow_second_page_link
    assert_select "article.custom-card", 1
  end

  test "T3A: /users (admin) — links de página só com o caminho, sem outro.example, com os filtros" do
    11.times { |index| create_user("user", "pessoa-#{index}") }
    filters = { query: "T3A", category_id: @category.id.to_s, scope: "created" }
    sign_in @admin

    get users_path, params: ATTACK_PARAMS.merge(filters)

    assert_response :success
    assert_page_links_safe users_path, filters
    follow_second_page_link
  end

  test "T3A: /teams — links de página só com o caminho, sem outro.example, com os filtros" do
    11.times { |index| Team.create!(name: "Equipe T3A #{@token} #{index}", creator: @admin, updater: @admin) }
    filters = { query: "T3A", category_id: @category.id.to_s, scope: "created" }
    sign_in create_user("user", "membro")

    get teams_path, params: ATTACK_PARAMS.merge(filters)

    assert_response :success
    assert_page_links_safe teams_path, filters
    follow_second_page_link
  end

  test "T3A: nenhuma chave reservada do url_for muda os links de página de /prompts, /users e /teams" do
    11.times do |index|
      create_prompt("Paginado T3A #{index}")
      create_user("user", "chave-#{index}")
      Team.create!(name: "Equipe T3A #{@token} #{index}", creator: @admin, updater: @admin)
    end

    cases = [ prompts_path, users_path, teams_path ].product(RESERVED_PROBES.map { |probe| probe.merge(page: 1) })
    failures = failures_for(cases, user: @admin) do |list_path|
      hrefs = css_select("nav.app-pagination-nav a.page-link").map { |link| link["href"] }
      next "sem links de página" if hrefs.empty?

      wrong = hrefs.grep_v(/\A#{Regexp.escape(list_path)}\?page=\d+\z/).uniq
      wrong.join(", ") if wrong.any?
    end

    assert_empty failures, "#{failures.size} de #{cases.size} sondas mudaram o link de página:\n#{failures.join("\n")}"
  end

  test "T3A: page como array ou hash não dá 500" do
    11.times do |index|
      create_prompt("Paginado T3A #{index}")
      create_user("user", "pagina-#{index}")
      Team.create!(name: "Equipe T3A #{@token} #{index}", creator: @admin, updater: @admin)
    end

    lists = [ prompts_path, users_path, teams_path, user_path(@admin) ]
    cases = lists.product([ { page: [ "2" ] }, { page: { x: "2" } } ])
    # Como qualquer página inválida: abre a 1ª.
    failures = failures_for(cases, user: @admin) do
      active = css_select("nav.app-pagination-nav .page-item.active").map { |node| node.text.strip }
      "página ativa #{active.inspect}, esperada [\"1\"]" unless active == [ "1" ]
    end

    assert_empty failures, "#{failures.size} de #{cases.size} pedidos falharam:\n#{failures.join("\n")}"
  end

  private

  # Faz o GET de cada [lista, query] e junta as falhas (status, exceção ou o que o bloco devolver), para a
  # mensagem listar todas e não parar na primeira. Entra de novo a cada pedido: uma exceção no meio do pedido
  # perde a sessão, e os casos seguintes dariam 302 para o login em vez do próprio resultado.
  def failures_for(cases, user:)
    cases.filter_map do |list_path, query|
      context = "#{list_path}?#{query.to_query}"
      sign_in user
      get list_path, params: query
      next "#{context}: status #{response.status}" unless response.successful?

      problem = yield(list_path)
      "#{context}: #{problem}" if problem
    rescue StandardError => e
      "#{context}: #{e.class}: #{e.message.lines.first&.strip}"
    end
  end

  # Todo link de página: caminho da própria lista, sem esquema, host, usuário nem âncora; nada das chaves
  # do ataque; os filtros da URL continuam lá. O link da página 2 é exatamente o caminho com os filtros.
  def assert_page_links_safe(list_path, filters)
    links = css_select("nav.app-pagination-nav a.page-link")
    assert_not_empty links

    links.each do |link|
      href = link["href"]
      uri = URI.parse(href)
      assert href.start_with?("/") && !href.start_with?("//"), href
      assert_nil uri.scheme, href
      assert_nil uri.host, href
      assert_nil uri.userinfo, href
      assert_nil uri.fragment, href
      assert_equal list_path, uri.path, href
      assert_not_includes href, "outro.example"
      assert_not_includes href, "javascript"

      query = Rack::Utils.parse_nested_query(uri.query)
      assert_empty query.keys & %w[host protocol], href
      filters.each { |key, value| assert_equal value, query[key.to_s], "#{key} em #{href}" }
    end

    second_page_link = links.find { |link| link.text.strip == "2" }
    assert second_page_link, "link da página 2"
    assert_equal "#{list_path}?#{filters.merge(page: 2).to_query}", second_page_link["href"]
  end

  def follow_second_page_link
    get css_select("nav.app-pagination-nav a.page-link").find { |link| link.text.strip == "2" }["href"]
    assert_response :success
    assert_select "nav.app-pagination-nav .page-item.active", text: "2"
  end

  def create_user(role, handle)
    User.create!(email: "t3a-#{handle}-#{@token}@example.com", name: "T3A #{handle} #{@token}", role: role,
                 password: "123456", password_confirmation: "123456")
  end

  def create_prompt(title)
    Prompt.create!(title: title, description: "Descricao", content: "Conteudo", category: @category, visibility: "public",
                   creator: @admin, updater: @admin)
  end
end
