require "test_helper"

# B4 (T31, D3): qualquer pessoa logada cria etiqueta pelo modal de etiquetas do editor, por JSON. Um nome que já
# existe em outra caixa (ou com outros espaços) devolve a existente com 200, sem criar outra.
# T32 (D3): admin e moderador listam, criam, renomeiam, excluem e mesclam na página "Categorias e etiquetas".
class TagsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(email: "tags-#{SecureRandom.hex(4)}@example.com", name: "Pessoa Comum", role: "user",
                         password: "123456", password_confirmation: "123456")
    @token = SecureRandom.hex(4)
  end

  test "B4: pessoa comum cria a etiqueta pelo editor (JSON, 201), em minúsculas" do
    sign_in @user

    assert_difference -> { Tag.count }, 1 do
      post tags_path, params: { tag: { name: "  Gestão   de Pessoas #{@token} " } }, as: :json
    end

    assert_response :created
    tag = Tag.find(response.parsed_body["id"])
    assert_equal({ "id" => tag.id, "name" => "gestão de pessoas #{@token}" }, response.parsed_body)
    assert_equal [ @user, @user ], [ tag.creator, tag.updater ]
  end

  test "B4: nome que já existe em outra caixa e com outros espaços devolve a existente (200) sem criar outra" do
    existing = Tag.create!(name: "copy writing #{@token}", creator: @user, updater: @user)
    sign_in @user

    assert_no_difference -> { Tag.count } do
      post tags_path, params: { tag: { name: "  COPY   Writing #{@token.upcase} " } }, as: :json
    end

    assert_response :ok
    assert_equal({ "id" => existing.id, "name" => existing.name }, response.parsed_body)
  end

  test "B4: sem login, o JSON responde 401 e não cria nada" do
    assert_no_difference -> { Tag.count } do
      post tags_path, params: { tag: { name: "sem login #{@token}" } }, as: :json
    end

    assert_response :unauthorized
  end

  test "B4: nome vazio ou com mais de 30 caracteres dá 422 com a mensagem traduzida" do
    sign_in @user

    assert_no_difference -> { Tag.count } do
      post tags_path, params: { tag: { name: "   " } }, as: :json
      assert_response :unprocessable_entity
      assert_equal [ "Nome não pode ficar em branco" ], response.parsed_body["errors"]

      post tags_path, params: { tag: { name: "x" * 31 } }, as: :json
      assert_response :unprocessable_entity
      assert_equal [ "Nome é muito longo (máximo: 30 caracteres)" ], response.parsed_body["errors"]
    end
  end

  # T32 (D3): pelo HTML, criar é o formulário da página "Categorias e etiquetas", que é de admin e moderador. Até a
  # T31, o HTML voltava para a página anterior (redirect_back), também no erro, porque não havia formulário para mostrar.
  test "T32: pelo formulário da página, o admin cria e volta para a lista; nome repetido avisa; erro dá 422 na página" do
    sign_in create_user("admin")

    post tags_path, params: { tag: { name: "Pelo HTML #{@token}" } }

    assert_redirected_to tags_path
    assert_equal "Etiqueta “pelo html #{@token}” criada.", flash[:success]
    assert Tag.exists?(name: "pelo html #{@token}")

    assert_no_difference -> { Tag.count } do
      post tags_path, params: { tag: { name: "PELO HTML #{@token}" } }
    end

    assert_redirected_to tags_path
    assert_equal "A etiqueta “pelo html #{@token}” já existe.", flash[:success]

    post tags_path, params: { tag: { name: "" } }

    assert_response :unprocessable_entity
    assert_select "form[action=?][method=post]", tags_path do
      assert_select "input[name='tag[name]'][autofocus]"
      assert_select "[role=alert] li", "Nome não pode ficar em branco"
    end
  end

  test "T32: pessoa comum não abre a página nem pela URL, não cria pelo HTML, e não renomeia nem exclui" do
    tag = create_tag("intocável #{@token}")
    prompt = create_prompt(tag)
    sign_in @user

    get tags_path
    assert_redirected_to root_path
    assert_equal I18n.t("flashes.forbidden"), flash[:error]

    get tags_path, as: :json
    assert_response :forbidden

    assert_no_difference -> { Tag.count } do
      post tags_path, params: { tag: { name: "pelo html #{@token}" } }
      assert_redirected_to root_path

      patch tag_path(tag), params: { tag: { name: "renomeada #{@token}" } }
      assert_redirected_to root_path

      delete tag_path(tag)
      assert_redirected_to root_path
    end

    assert_equal "intocável #{@token}", tag.reload.name
    assert_equal [ tag ], prompt.reload.tags
  end

  test "T32: admin e moderador abrem a aba de etiquetas, com a contagem de prompts e sem N+1" do
    used = create_tag("aaa usada #{@token}")
    unused = create_tag("bbb sem uso #{@token}")
    create_prompt(used)

    %w[admin moderator].each do |role|
      sign_in create_user(role)
      get tags_path

      assert_response :success
      assert_select ".nav-tabs a.active[href=?][aria-current=page]", tags_path, text: I18n.t("taxonomies.tabs.tags")
      assert_select "li#tag_#{used.id}", text: /#{used.name}.*1 prompt/m
      assert_select "li#tag_#{unused.id}", text: /#{unused.name}.*0 prompts/m
      # O destino da etiqueta é opcional: sem ele, ela só sai dos prompts.
      assert_select "li#tag_#{used.id} input[name=target_name][list=tag-names]:not([required])"
      assert_select "datalist#tag-names option[value=?]", used.name
    end

    before = queries_count { get tags_path }
    3.times { |index| create_prompt(create_tag("extra #{index} #{@token}")) }

    assert_equal before, queries_count { get tags_path }
  end

  test "T32: renomear grava em minúsculas; nome que já existe (sem caixa) dá 422 com o erro na linha" do
    create_tag("gpt #{@token}")
    tag = create_tag("ia #{@token}")
    sign_in create_user("moderator")

    patch tag_path(tag), params: { tag: { name: "  GPT   #{@token.upcase} " } }

    assert_response :unprocessable_entity
    assert_equal "ia #{@token}", tag.reload.name
    assert_select "#rename_tag_#{tag.id}.collapse.show [role=alert] li", "Nome já está em uso"

    patch tag_path(tag), params: { tag: { name: "IA Generativa #{@token}" } }

    assert_response :see_other
    assert_redirected_to tags_path
    assert_equal "Etiqueta renomeada para “ia generativa #{@token}”.", flash[:success]
    assert_equal "ia generativa #{@token}", tag.reload.name
  end

  test "T32: excluir etiqueta tira-a dos prompts, que continuam com as outras (303)" do
    tag = create_tag("sai #{@token}")
    other = create_tag("fica #{@token}")
    prompts = [ create_prompt(tag), create_prompt(tag, other) ]
    sign_in create_user("admin")

    assert_difference -> { PromptTag.count }, -2 do
      delete tag_path(tag)
    end

    assert_response :see_other
    assert_redirected_to tags_path
    assert_equal "Etiqueta “sai #{@token}” excluída.", flash[:success]
    assert_not Tag.exists?(tag.id)
    assert_equal [ [], [ other ] ], prompts.map { |prompt| prompt.reload.tags.to_a }
  end

  test "T32: excluir com destino mescla: a de destino fica no lugar, sem repetir e sem passar do limite" do
    source = create_tag("origem #{@token}")
    target = create_tag("destino #{@token}")
    others = Array.new(Prompt::MAX_TAGS - 1) { |index| create_tag("outra #{index} #{@token}") }
    only_source = create_prompt(source)
    both = create_prompt(source, target)
    full = create_prompt(source, *others)
    sign_in create_user("moderator")

    delete tag_path(source), params: { target_name: "DESTINO #{@token.upcase}" }

    assert_response :see_other
    assert_redirected_to tags_path
    assert_equal "Etiqueta “origem #{@token}” excluída. Os prompts dela passaram a usar “destino #{@token}”.", flash[:success]
    assert_not Tag.exists?(source.id)
    assert_equal [ target ], only_source.reload.tags.to_a
    assert_equal [ target ], both.reload.tags.to_a
    assert_equal [ target, *others ].map(&:id).sort, full.reload.tag_ids.sort
  end

  test "T32: destino que não existe dá 422 com o erro na linha, e nada muda" do
    tag = create_tag("fica #{@token}")
    prompt = create_prompt(tag)
    sign_in create_user("admin")

    assert_no_difference -> { Tag.count } do
      delete tag_path(tag), params: { target_name: "não existe #{@token}" }
    end

    assert_response :unprocessable_entity
    assert_select "#delete_tag_#{tag.id}.collapse.show [role=alert]", "“não existe #{@token}” não existe: escolha um nome da lista."
    assert_equal [ tag ], prompt.reload.tags
  end

  test "T32: rate_limit no create: pelo editor, 429 com o erro (JSON); pelo formulário, volta para a lista com o aviso" do
    with_rate_limit_counter(TagsController) do
      sign_in @user

      TaxonomyManagement::CREATIONS_PER_MINUTE.times do |index|
        post tags_path, params: { tag: { name: "limite #{index} #{@token}" } }, as: :json
        assert_response :created
      end

      assert_no_difference -> { Tag.count } do
        post tags_path, params: { tag: { name: "uma a mais #{@token}" } }, as: :json
      end

      assert_response :too_many_requests
      assert_equal [ I18n.t("flashes.too_many_creations") ], response.parsed_body["errors"]

      sign_in create_user("moderator")
      TaxonomyManagement::CREATIONS_PER_MINUTE.times do |index|
        post tags_path, params: { tag: { name: "html #{index} #{@token}" } }
      end

      assert_no_difference -> { Tag.count } do
        post tags_path, params: { tag: { name: "html a mais #{@token}" } }
      end

      assert_redirected_to tags_path
      assert_equal I18n.t("flashes.too_many_creations"), flash[:error]
    end
  end

  private

  def create_user(role)
    User.create!(email: "tags-#{role}-#{SecureRandom.hex(4)}@example.com", name: "Pessoa #{role}", role: role,
                 password: "123456", password_confirmation: "123456")
  end

  def create_tag(name)
    Tag.create!(name: name, creator: @user, updater: @user)
  end

  def create_prompt(*tags)
    @category ||= Category.create!(name: "Categoria etiquetas #{@token}", creator: @user, updater: @user)
    Prompt.create!(title: "Prompt T32", description: "Descrição", content: "Conteúdo", category: @category,
                   visibility: "public", is_anonymous: false, creator: @user, updater: @user, tags: tags)
  end
end
