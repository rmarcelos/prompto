require "test_helper"

# Concern Authorization (T11): authorize!, o helper policy(record) nas views e a resposta padrão
# para quem não pode. Usa um controller de teste e a regra real de CategoryPolicy#merge? (D3:
# só admin e moderador mesclam), que ainda não tem controller próprio.
class AuthorizationTest < ActionDispatch::IntegrationTest
  class ProbesController < ApplicationController
    before_action :require_user

    def show
      authorize! Category, :merge?
      head :ok
    end

    def helper
      render inline: "<%= policy(Category).merge? %>"
    end
  end

  with_routing do |routes|
    routes.draw do
      root to: "authorization_test/probes#show"
      get "probe", to: "authorization_test/probes#show"
      get "probe/helper", to: "authorization_test/probes#helper"
      get "anterior", to: "authorization_test/probes#helper"
    end
  end

  setup do
    @user = User.create!(email: "authz-comum-#{SecureRandom.hex(4)}@example.com", name: "Authz Comum", role: "user",
                         password: "123456", password_confirmation: "123456")
    @admin = User.create!(email: "authz-admin-#{SecureRandom.hex(4)}@example.com", name: "Authz Admin", role: "admin",
                          password: "123456", password_confirmation: "123456")
  end

  test "quem pode passa" do
    sign_in @admin
    get "/probe"

    assert_response :ok
  end

  test "HTML: quem não pode volta para a página anterior com o aviso" do
    sign_in @user
    get "/probe", headers: { "HTTP_REFERER" => "http://www.example.com/anterior" }

    assert_redirected_to "http://www.example.com/anterior"
    assert_equal I18n.t("flashes.forbidden"), flash[:error]
  end

  test "HTML: sem página anterior, vai para o início" do
    sign_in @user
    get "/probe"

    assert_redirected_to "http://www.example.com/"
    assert_equal I18n.t("flashes.forbidden"), flash[:error]
  end

  test "HTML: página anterior de outro site não é seguida" do
    sign_in @user
    get "/probe", headers: { "HTTP_REFERER" => "https://outro-site.example.org/x" }

    assert_redirected_to "http://www.example.com/"
  end

  test "HTML: página anterior igual à página negada vai para o início, sem laço" do
    sign_in @user
    get "/probe?page=2", headers: { "HTTP_REFERER" => "http://www.example.com/probe?page=1" }

    assert_redirected_to "http://www.example.com/"
    assert_equal I18n.t("flashes.forbidden"), flash[:error]
  end

  test "JSON: quem não pode recebe 403" do
    sign_in @user
    get "/probe", as: :json

    assert_response :forbidden
  end

  test "views usam policy(record) para esconder o que a pessoa não pode fazer" do
    sign_in @user
    get "/probe/helper"
    assert_equal "false", response.body

    sign_out @user
    sign_in @admin
    get "/probe/helper"
    assert_equal "true", response.body
  end
end
