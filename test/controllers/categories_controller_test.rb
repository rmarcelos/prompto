require "test_helper"

# B4 (T30, D3): qualquer pessoa logada cria categoria pelo combobox do editor, por JSON. Um nome que já existe
# em outra caixa (ou com outros espaços) devolve a existente com 200, sem criar outra.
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

  test "B4: sem JS (HTML), cria e volta para a página anterior com o aviso" do
    sign_in @user

    post categories_path, params: { category: { name: "Pelo HTML #{@token}" } }, headers: { "HTTP_REFERER" => new_prompt_url }

    assert_redirected_to new_prompt_url
    assert_equal "Categoria “Pelo HTML #{@token}” criada.", flash[:success]
    assert Category.exists?(name: "Pelo HTML #{@token}")

    assert_no_difference -> { Category.count } do
      post categories_path, params: { category: { name: "pelo html #{@token}" } }, headers: { "HTTP_REFERER" => new_prompt_url }
    end

    assert_redirected_to new_prompt_url
    assert_equal "A categoria “Pelo HTML #{@token}” já existe.", flash[:success]

    post categories_path, params: { category: { name: "" } }, headers: { "HTTP_REFERER" => new_prompt_url }

    assert_redirected_to new_prompt_url
    assert_equal "Nome não pode ficar em branco", flash[:error]
  end
end
