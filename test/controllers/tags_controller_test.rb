require "test_helper"

# B4 (T31, D3): qualquer pessoa logada cria etiqueta pelo modal de etiquetas do editor, por JSON. Um nome que já
# existe em outra caixa (ou com outros espaços) devolve a existente com 200, sem criar outra.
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

  test "B4: sem JS (HTML), cria e volta para a página anterior com o aviso" do
    sign_in @user

    post tags_path, params: { tag: { name: "Pelo HTML #{@token}" } }, headers: { "HTTP_REFERER" => new_prompt_url }

    assert_redirected_to new_prompt_url
    assert_equal "Etiqueta “pelo html #{@token}” criada.", flash[:success]
    assert Tag.exists?(name: "pelo html #{@token}")

    assert_no_difference -> { Tag.count } do
      post tags_path, params: { tag: { name: "PELO HTML #{@token}" } }, headers: { "HTTP_REFERER" => new_prompt_url }
    end

    assert_redirected_to new_prompt_url
    assert_equal "A etiqueta “pelo html #{@token}” já existe.", flash[:success]

    post tags_path, params: { tag: { name: "" } }, headers: { "HTTP_REFERER" => new_prompt_url }

    assert_redirected_to new_prompt_url
    assert_equal "Nome não pode ficar em branco", flash[:error]
  end
end
