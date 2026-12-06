ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end

module ActionDispatch
  class IntegrationTest
    # `sign_in user` autentica pelo Warden sem passar pela tela de login.
    # Os testes do próprio login usam as rotas reais do Devise (user_session_path).
    include Devise::Test::IntegrationHelpers
  end
end
