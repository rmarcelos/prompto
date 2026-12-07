require "test_helper"

# T24: o layouts/_messages desenha um alerta por chave do flash. Na sessão expirada, o Devise grava a
# mensagem em flash[:alert] e também flash[:timedout] = true, que não é mensagem: aparecia um segundo
# alerta com o texto "true" na tela de login.
class FlashMessagesTest < ActionDispatch::IntegrationTest
  FLASH_ALERT = "[role=alert].alert-dismissible".freeze

  test "T24: a sessão expirada mostra um alerta só, sem o 'true' do flash[:timedout]" do
    sign_in User.create!(email: "t24-flash-#{SecureRandom.hex(4)}@example.com", name: "T24 Flash", role: "user",
                         password: "123456", password_confirmation: "123456")
    get prompts_path
    assert_response :success

    travel(Devise.timeout_in + 1.minute) do
      get prompts_path
      follow_redirect! while response.redirect?
    end

    assert_equal new_user_session_path, path
    assert_select FLASH_ALERT, { text: "true", count: 0 }, "alerta com o valor de flash[:timedout]"
    assert_select FLASH_ALERT, 1
    assert_select "#{FLASH_ALERT}.alert-danger", text: I18n.t("devise.failure.timeout")
  end

  test "T24: as mensagens de texto continuam aparecendo, com a cor do tipo" do
    regular = User.create!(email: "t24-flash-comum-#{SecureRandom.hex(4)}@example.com", name: "T24 Comum", role: "user",
                           password: "123456", password_confirmation: "123456")
    sign_in regular

    # /users é só para admin: volta para a página anterior com flash[:error].
    get users_path, headers: { "HTTP_REFERER" => "http://www.example.com#{prompts_path}" }
    follow_redirect!

    assert_response :success
    assert_select FLASH_ALERT, 1
    assert_select "#{FLASH_ALERT}.alert-danger", text: I18n.t("flashes.forbidden")
  end
end
