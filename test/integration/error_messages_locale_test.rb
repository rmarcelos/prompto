require "test_helper"

# T27 (B23): as mensagens de validação saem em pt-BR. Faltavam no pt-BR.yml as mensagens padrão do Rails
# (`errors.messages.blank`, `required`…), e quem salvava um prompt sem categoria via
# "Categoria Translation missing. Options considered were: …". A senha curta saía "Senha Senha muito pequena",
# porque a tradução repetia o nome do campo, que o Rails já põe na frente da mensagem.
class ErrorMessagesLocaleTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze

  # As mensagens padrão que o Rails traz em inglês. O pt-BR precisa ter cada uma delas.
  RAILS_LOCALE_FILES = {
    "activemodel" => "lib/active_model/locale/en.yml",
    "activerecord" => "lib/active_record/locale/en.yml"
  }.freeze

  # As mensagens do Devise que os módulos do User usam (database_authenticatable, timeoutable), mais a de
  # conta inativa, que o Devise usa para qualquer model autenticável.
  DEVISE_KEYS = %w[
    devise.failure.already_authenticated devise.failure.inactive devise.failure.invalid
    devise.failure.not_found_in_database devise.failure.timeout devise.failure.unauthenticated
    devise.sessions.already_signed_out devise.sessions.signed_in devise.sessions.signed_out
  ].freeze

  test "B23: prompt sem categoria mostra a mensagem em pt-BR, sem Translation missing" do
    sign_in create_user("user")

    assert_no_difference("Prompt.count") do
      post prompts_path, params: { prompt: { title: "Prompt B23", description: "Descrição B23", content: "Conteúdo B23",
                                             category_id: "", visibility: "public", is_anonymous: false,
                                             tag_ids: [], team_ids: [] } }
    end

    assert_response :unprocessable_entity
    assert_select "[role=alert] li", text: "Categoria não pode ficar em branco"
    assert_select "[role=alert] li", text: /\ACategory\b/, count: 0
    assert_no_match(/translation missing/i, response.body)
  end

  test "B23: a senha curta não repete o nome do campo" do
    sign_in create_user("admin")
    minimum = Devise.password_length.min
    short_password = "a" * (minimum - 1)

    assert_no_difference("User.count") do
      post users_path, params: { user: { name: "Pessoa B23", email: "b23-nova-#{SecureRandom.hex(4)}@example.com",
                                         role: "user", password: short_password,
                                         password_confirmation: short_password } }
    end

    assert_response :unprocessable_entity
    assert_select "[role=alert] li", text: "Senha é muito curta (mínimo: #{minimum} caracteres)"
    assert_no_match(/Senha Senha/, response.body)
    assert_no_match(/translation missing/i, response.body)
  end

  test "B23: o pt-BR tem todas as mensagens de erro padrão do Rails" do
    rails_keys = RAILS_LOCALE_FILES.flat_map do |gem_name, path|
      leaf_keys(YAML.load_file(File.join(Gem.loaded_specs.fetch(gem_name).full_gem_path, path)).fetch("en"))
    end

    assert_includes rails_keys, "errors.messages.blank"
    missing = rails_keys.reject { |key| I18n.exists?(key, :"pt-BR") }
    assert_empty missing, "faltam no pt-BR.yml: #{missing.join(', ')}"
  end

  # Quem ficava parado mais que o Devise.timeout_in voltava ao login com
  # "Translation missing … pt-BR.devise.failure.timeout".
  test "B23: a sessão expirada volta ao login com a mensagem em pt-BR" do
    sign_in create_user("user")
    get prompts_path
    assert_response :success

    # O Devise redireciona para a mesma página e, dali, para o login, guardando a mensagem no flash.
    travel(Devise.timeout_in + 1.minute) do
      get prompts_path
      assert_response :redirect
      follow_redirect! while response.redirect?
    end

    assert_equal new_user_session_path, path
    assert_select "[role=alert]", text: /Sua sessão expirou\. Entre novamente para continuar\./
    assert_no_match(/translation missing/i, response.body)
  end

  test "B23: o pt-BR tem as mensagens do Devise que os módulos do User usam" do
    missing = DEVISE_KEYS.reject { |key| I18n.exists?(key, :"pt-BR") }
    assert_empty missing, "faltam no pt-BR.yml: #{missing.join(', ')}"
  end

  private

  def create_user(role)
    User.create!(email: "b23-#{role}-#{SecureRandom.hex(4)}@example.com", name: "B23 #{role}", role: role,
                 password: PASSWORD, password_confirmation: PASSWORD)
  end

  def leaf_keys(hash, prefix = nil)
    hash.flat_map do |key, value|
      full_key = [ prefix, key ].compact.join(".")
      value.is_a?(Hash) ? leaf_keys(value, full_key) : [ full_key ]
    end
  end
end
