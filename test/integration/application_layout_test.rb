require "test_helper"

class ApplicationLayoutTest < ActionDispatch::IntegrationTest
  test "B19: o html declara lang pt-BR no locale padrão" do
    assert_equal :"pt-BR", I18n.default_locale

    get new_user_session_path

    assert_response :success
    assert_select "html[lang=?]", "pt-BR"
  end

  # A aplicação ainda não troca de locale por requisição (D8: interface só em pt-BR).
  # O with_locale faz o mesmo que um futuro around_action :switch_locale faria.
  test "B19: o html declara lang en quando o locale é inglês" do
    I18n.with_locale(:en) { get new_user_session_path }

    assert_response :success
    assert_select "html[lang=?]", "en"
  end
end
