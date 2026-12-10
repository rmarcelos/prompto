require "test_helper"

# T22 (B5): o Turbo guardava um snapshot das páginas do editor com o DOM já renderizado pelo Vue (e com
# data-vue-mounted). Ao voltar ou avançar, o snapshot voltava sem o template original, o Vue não montava de novo,
# e etiquetas, categoria, visibilidade, curtir e anônimo ficavam mortos. A correção provisória, até a T45:
# - as páginas do editor (new, edit, show e o formulário devolvido com erro) pedem ao Turbo para não guardar
#   cópia (turbo-cache-control no-cache). Voltar e avançar buscam o HTML do servidor, com o estado atual;
# - o script do editor (_vue_app) tira os próprios listeners e desmonta o Vue em turbo:before-render, sem flag
#   no body nem na raiz.
# O comportamento no navegador (voltar e avançar várias vezes, listeners que não se acumulam, nada enviado em
# dobro) está no relatório da T22 e na linha B5 de plano-execucao/verificacao/verificar.js. O teste de sistema
# fica para a T61.
class PromptEditorTurboCacheTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze
  NO_CACHE = 'head meta[name="turbo-cache-control"][content="no-cache"]'.freeze
  ANY_CACHE_CONTROL = 'meta[name="turbo-cache-control"]'.freeze

  setup do
    token = SecureRandom.hex(4)
    @author = create_user("autor-#{token}")
    @viewer = create_user("leitor-#{token}")
    @category = Category.create!(name: "Categoria B5 #{token}", creator: @author, updater: @author)
    @prompt = Prompt.create!(title: "Prompt B5 #{token}", description: "Descrição", content: "<p>Conteúdo</p>",
                             category: @category, visibility: "public", is_anonymous: false,
                             creator: @author, updater: @author)
  end

  test "B5: editor responde depois de voltar e avançar: as páginas do editor ficam fora do cache do Turbo" do
    sign_in @author

    [ new_prompt_path, prompt_path(@prompt), edit_prompt_path(@prompt) ].each do |path|
      get path

      assert_response :success
      assert_select NO_CACHE, { count: 1 }, path
    end

    sign_in @viewer

    get prompt_path(@prompt)

    assert_response :success
    assert_select NO_CACHE, { count: 1 }, "leitor"
  end

  test "B5: o formulário devolvido com erro (422) também fica fora do cache do Turbo" do
    sign_in @author

    post prompts_path, params: { prompt: { title: "", description: "Descrição", content: "<p>Conteúdo</p>",
                                           category_id: @category.id, visibility: "public" } }

    assert_response :unprocessable_entity
    assert_select NO_CACHE, { count: 1 }, "create com erro"

    patch prompt_path(@prompt), params: { prompt: { title: "" } }

    assert_response :unprocessable_entity
    assert_select NO_CACHE, { count: 1 }, "update com erro"
  end

  test "B5: as outras páginas continuam no cache do Turbo" do
    sign_in @author

    [ prompts_path, user_path(@author) ].each do |path|
      get path

      assert_response :success
      assert_select ANY_CACHE_CONTROL, { count: 0 }, path
    end
  end

  # Provisório, como o script inline: a T45 leva o editor para módulos do importmap e troca este teste.
  test "B5: o script do editor se desliga em turbo:before-render e não marca o body nem a raiz" do
    sign_in @author

    get prompt_path(@prompt)

    assert_response :success
    script = Nokogiri::HTML5(response.body).css("body script").map(&:text).find { |text| text.include?("createApp") }
    assert script, "script do editor (_vue_app) não encontrado"
    [ /addEventListener\(\s*["']turbo:before-render["']\s*,\s*teardown\b/, /lifecycle\.abort\(\)/,
      /app\.unmount\(\)/ ].each do |code|
      assert_match code, script, "o script do editor deveria ter: #{code.source}"
    end
    flags = script.scan(/vueMounted|dataset\.\w+Bound\b/).uniq
    assert_empty flags, "o script do editor não deveria marcar o body nem a raiz"
  end

  private

  def create_user(handle)
    User.create!(email: "b5-#{handle}@example.com", name: "Usuário #{handle}", role: "user",
                 password: PASSWORD, password_confirmation: PASSWORD)
  end
end
