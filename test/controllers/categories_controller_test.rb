require "test_helper"

# B4 (T30, D3): qualquer pessoa logada cria categoria pelo combobox do editor, por JSON. Um nome que já existe
# em outra caixa (ou com outros espaços) devolve a existente com 200, sem criar outra.
# T32 (D3): admin e moderador listam, criam, renomeiam, excluem e mesclam na página "Categorias e etiquetas".
class CategoriesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(email: "categories-#{SecureRandom.hex(4)}@example.com", name: "Pessoa Comum", role: "user",
                         password: "123456", password_confirmation: "123456")
    @token = SecureRandom.hex(4)
  end

  test "B4: pessoa comum cria a categoria pelo editor (JSON, 201)" do
    sign_in @user

    assert_difference -> { Category.count }, 1 do
      post categories_path, params: { category: { name: "  Gestão   de Pessoas #{@token} " } }, as: :json
    end

    assert_response :created
    category = Category.find(response.parsed_body["id"])
    assert_equal({ "id" => category.id, "name" => "Gestão de Pessoas #{@token}" }, response.parsed_body)
    assert_equal [ @user, @user ], [ category.creator, category.updater ]
  end

  test "B4: nome que já existe em outra caixa e com outros espaços devolve a existente (200) sem criar outra" do
    existing = Category.create!(name: "Marketing Digital #{@token}", creator: @user, updater: @user)
    sign_in @user

    assert_no_difference -> { Category.count } do
      post categories_path, params: { category: { name: "  marketing   DIGITAL #{@token.upcase} " } }, as: :json
    end

    assert_response :ok
    assert_equal({ "id" => existing.id, "name" => existing.name }, response.parsed_body)
  end

  test "B4: sem login, o JSON responde 401 e não cria nada" do
    assert_no_difference -> { Category.count } do
      post categories_path, params: { category: { name: "Sem login #{@token}" } }, as: :json
    end

    assert_response :unauthorized
  end

  test "B4: nome vazio ou com mais de 50 caracteres dá 422 com a mensagem traduzida" do
    sign_in @user

    assert_no_difference -> { Category.count } do
      post categories_path, params: { category: { name: "   " } }, as: :json
      assert_response :unprocessable_entity
      assert_equal [ "Nome não pode ficar em branco" ], response.parsed_body["errors"]

      post categories_path, params: { category: { name: "x" * 51 } }, as: :json
      assert_response :unprocessable_entity
      assert_equal [ "Nome é muito longo (máximo: 50 caracteres)" ], response.parsed_body["errors"]
    end
  end

  # T32 (D3): pelo HTML, criar é o formulário da página "Categorias e etiquetas", que é de admin e moderador. Até a
  # T31, o HTML voltava para a página anterior (redirect_back), também no erro, porque não havia formulário para mostrar.
  test "T32: pelo formulário da página, o moderador cria e volta para a lista; nome repetido avisa; erro dá 422 na página" do
    sign_in create_user("moderator")

    post categories_path, params: { category: { name: "Pelo HTML #{@token}" } }

    assert_redirected_to categories_path
    assert_equal "Categoria “Pelo HTML #{@token}” criada.", flash[:success]
    assert Category.exists?(name: "Pelo HTML #{@token}")

    assert_no_difference -> { Category.count } do
      post categories_path, params: { category: { name: "pelo html #{@token}" } }
    end

    assert_redirected_to categories_path
    assert_equal "A categoria “Pelo HTML #{@token}” já existe.", flash[:success]

    post categories_path, params: { category: { name: "x" * 51 } }

    assert_response :unprocessable_entity
    assert_select "form[action=?][method=post]", categories_path do
      assert_select "input[name='category[name]'][value=?][autofocus]", "x" * 51
      assert_select "[role=alert] li", "Nome é muito longo (máximo: 50 caracteres)"
    end
  end

  test "T32: pessoa comum não cria pelo formulário HTML (é da página de gestão), mas continua criando pelo editor (JSON)" do
    sign_in @user

    assert_no_difference -> { Category.count } do
      post categories_path, params: { category: { name: "Pelo HTML #{@token}" } }
    end

    assert_redirected_to root_path
    assert_equal I18n.t("flashes.forbidden"), flash[:error]

    post categories_path, params: { category: { name: "Pelo editor #{@token}" } }, as: :json
    assert_response :created
  end

  test "T32: pessoa comum não abre a página nem pela URL, e não renomeia nem exclui" do
    category = create_category("Intocável #{@token}")
    target = create_category("Destino #{@token}")
    prompt = create_prompt(category)
    sign_in @user

    get categories_path
    assert_redirected_to root_path
    assert_equal I18n.t("flashes.forbidden"), flash[:error]

    get categories_path, as: :json
    assert_response :forbidden

    patch category_path(category), params: { category: { name: "Renomeada #{@token}" } }
    assert_redirected_to root_path
    assert_equal I18n.t("flashes.forbidden"), flash[:error]

    assert_no_difference -> { Category.count } do
      delete category_path(target)
      assert_redirected_to root_path

      delete category_path(category), params: { target_name: target.name }
      assert_redirected_to root_path
    end

    assert_equal "Intocável #{@token}", category.reload.name
    assert_equal category, prompt.reload.category
  end

  test "T32: sem login, a página manda para o login" do
    get categories_path

    assert_redirected_to new_user_session_path
  end

  test "T32: admin e moderador abrem a página, com as categorias em ordem e a contagem de prompts" do
    used = create_category("Aaa usada #{@token}")
    unused = create_category("Bbb sem uso #{@token}")
    2.times { create_prompt(used) }

    %w[admin moderator].each do |role|
      sign_in create_user(role)
      get categories_path

      assert_response :success
      assert_select "h1", I18n.t("taxonomies.title")
      assert_select ".nav-tabs a.active[href=?][aria-current=page]", categories_path, text: I18n.t("taxonomies.tabs.categories")
      assert_select ".nav-tabs a[href=?]", tags_path, text: I18n.t("taxonomies.tabs.tags")
      assert_select "li#category_#{used.id}", text: /#{used.name}.*2 prompts/m
      assert_select "li#category_#{unused.id}", text: /#{unused.name}.*0 prompts/m
      assert_operator response.body.index(used.name), :<, response.body.index(unused.name)
      # Excluir a que tem prompts pede o destino (obrigatório), da lista de nomes da página; a sem prompts sai direto.
      assert_select "li#category_#{used.id} form[action=?] input[name=target_name][required][list=category-names]", category_path(used)
      assert_select "li#category_#{unused.id} form[action=?] input[name=target_name]", category_path(unused), count: 0
      assert_select "datalist#category-names option[value=?]", used.name
    end
  end

  test "T32: a contagem de prompts sai de uma consulta só, sem uma por categoria (N+1)" do
    sign_in create_user("admin")
    create_prompt(create_category("Primeira #{@token}"))
    get categories_path

    before = queries_count { get categories_path }
    3.times { |index| create_prompt(create_category("Extra #{index} #{@token}")) }
    after = queries_count { get categories_path }

    assert_response :success
    assert_equal before, after
  end

  test "T32: os nomes saem só escapados pelo ERB, e a página não usa o Vue (T2A)" do
    create_category("<b>negrito</b> {{ 7*7 }} #{@token}")
    sign_in create_user("admin")

    get categories_path

    assert_response :success
    assert_includes response.body, "&lt;b&gt;negrito&lt;/b&gt; {{ 7*7 }} #{@token}"
    assert_not_includes response.body, "<b>negrito</b>"
    assert_select "#prompt-form-app, [v-text], [v-model], [v-html]", 0
  end

  test "T32: admin renomeia a categoria e volta para a lista com o aviso" do
    category = create_category("Antigo #{@token}")
    admin = create_user("admin")
    sign_in admin

    patch category_path(category), params: { category: { name: "  Novo   nome #{@token} " } }

    assert_response :see_other
    assert_redirected_to categories_path
    assert_equal "Categoria renomeada para “Novo nome #{@token}”.", flash[:success]
    assert_equal [ "Novo nome #{@token}", admin ], [ category.reload.name, category.updater ]
  end

  test "T32: renomear para um nome que já existe (sem caixa) dá 422, com o erro e o caminho da mesclagem na própria linha" do
    create_category("Marketing #{@token}")
    category = create_category("Vendas #{@token}")
    sign_in create_user("moderator")

    patch category_path(category), params: { category: { name: "MARKETING #{@token.upcase}" } }

    assert_response :unprocessable_entity
    assert_equal "Vendas #{@token}", category.reload.name
    assert_select "#rename_category_#{category.id}.collapse.show" do
      assert_select "form[action=?]", category_path(category)
      assert_select "input[name='category[name]'][value=?][autofocus]", "MARKETING #{@token.upcase}"
      assert_select "[role=alert] li", "Nome já está em uso"
      assert_select "p", I18n.t("taxonomies.rename_taken_hint")
    end
    assert_select "button[data-bs-target=?][aria-expanded=true]", "#rename_category_#{category.id}"
    # A linha mostra o nome que está gravado, e só o painel que falhou fica aberto.
    assert_select "li#category_#{category.id} > div > span.fw-semibold", "Vendas #{@token}"
    assert_select ".collapse.show", 1

    patch category_path(category), params: { category: { name: "  " } }

    assert_response :unprocessable_entity
    assert_select "#rename_category_#{category.id} [role=alert] li", "Nome não pode ficar em branco"
  end

  test "T32: categoria sem prompts sai direto (303)" do
    category = create_category("Sem prompts #{@token}")
    sign_in create_user("moderator")

    assert_difference -> { Category.count }, -1 do
      delete category_path(category)
    end

    assert_response :see_other
    assert_redirected_to categories_path
    assert_equal "Categoria “Sem prompts #{@token}” excluída.", flash[:success]
  end

  test "T32: categoria com prompts não sai sem destino: 422 com o erro na linha, e nada muda" do
    category = create_category("Em uso #{@token}")
    prompt = create_prompt(category)
    sign_in create_user("admin")

    assert_no_difference -> { Category.count } do
      delete category_path(category)
    end

    assert_response :unprocessable_entity
    assert_equal category, prompt.reload.category
    assert_select "#delete_category_#{category.id}.collapse.show [role=alert]",
                  I18n.t("activerecord.errors.models.category.restrict_dependent_destroy.has_many")
  end

  test "T32: excluir com destino mescla: os prompts passam para a categoria de destino, achada sem caixa" do
    source = create_category("Origem #{@token}")
    target = create_category("Destino #{@token}")
    prompts = Array.new(2) { create_prompt(source) }
    sign_in create_user("moderator")

    delete category_path(source), params: { target_name: "  DESTINO #{@token.upcase} " }

    assert_response :see_other
    assert_redirected_to categories_path
    assert_equal "Categoria “Origem #{@token}” excluída. Os prompts dela passaram para “Destino #{@token}”.", flash[:success]
    assert_not Category.exists?(source.id)
    assert_equal [ target ] * 2, prompts.map { |prompt| prompt.reload.category }
  end

  test "T32: destino que não existe, ou a própria categoria, dá 422 com o erro na linha, e nada muda" do
    category = create_category("Fica #{@token}")
    prompt = create_prompt(category)
    sign_in create_user("admin")

    assert_no_difference -> { Category.count } do
      delete category_path(category), params: { target_name: "Não existe #{@token}" }

      assert_response :unprocessable_entity
      assert_select "#delete_category_#{category.id}.collapse.show" do
        assert_select "input[name=target_name][value=?][autofocus]", "Não existe #{@token}"
        assert_select "[role=alert]", "“Não existe #{@token}” não existe: escolha um nome da lista."
      end

      delete category_path(category), params: { target_name: "fica #{@token}" }

      assert_response :unprocessable_entity
      assert_select "#delete_category_#{category.id} [role=alert]", "Escolha um destino diferente deste."
    end

    assert_equal category, prompt.reload.category
  end

  # Encaminhado pela T30: o servidor ignora maiúsculas e minúsculas, mas não os acentos. "Educacao" e "Educação"
  # podem existir juntas (lista do editor velha, ou POST direto); a mesclagem junta as duas.
  test "T32 (B4): variantes com acento podem existir, e a mesclagem junta as duas" do
    without_accent = create_category("Educacao #{@token}")
    with_accent = create_category("Educação #{@token}")
    prompt = create_prompt(without_accent)
    sign_in create_user("admin")

    delete category_path(without_accent), params: { target_name: with_accent.name }

    assert_redirected_to categories_path
    assert_equal with_accent, prompt.reload.category
    assert_equal [ with_accent.name ], Category.where("name LIKE ?", "Educa%#{@token}").pluck(:name)
  end

  test "T32: rate_limit no create, por pessoa: depois do limite por minuto, 429 com o erro (JSON)" do
    with_rate_limit_counter(CategoriesController) do
      sign_in @user

      TaxonomyManagement::CREATIONS_PER_MINUTE.times do |index|
        post categories_path, params: { category: { name: "Limite #{index} #{@token}" } }, as: :json
        assert_response :created
      end

      assert_no_difference -> { Category.count } do
        post categories_path, params: { category: { name: "Uma a mais #{@token}" } }, as: :json
      end

      assert_response :too_many_requests
      assert_equal [ I18n.t("flashes.too_many_creations") ], response.parsed_body["errors"]

      # O limite é de cada pessoa: numa instalação por empresa (D10), todos podem sair pelo mesmo IP.
      sign_in create_user("user")
      post categories_path, params: { category: { name: "Outra pessoa #{@token}" } }, as: :json
      assert_response :created
    end
  end

  private

  def create_user(role)
    User.create!(email: "categories-#{role}-#{SecureRandom.hex(4)}@example.com", name: "Pessoa #{role}", role: role,
                 password: "123456", password_confirmation: "123456")
  end

  def create_category(name)
    Category.create!(name: name, creator: @user, updater: @user)
  end

  def create_prompt(category)
    Prompt.create!(title: "Prompt T32", description: "Descrição", content: "Conteúdo", category: category,
                   visibility: "public", is_anonymous: false, creator: @user, updater: @user)
  end
end
