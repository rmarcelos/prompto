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

# B4: as corridas de criação de categoria (T30) e de etiqueta (T31), que usam CaseInsensitiveName.
module ClassMethodReplacement
  private

  # Troca um método de classe durante o bloco. O Minitest 6 não traz mais o stub (minitest/mock).
  def replacing_class_method(klass, name, implementation)
    singleton = klass.singleton_class
    own_method = singleton.instance_method(name) if singleton.method_defined?(name, false) || singleton.private_method_defined?(name, false)
    singleton.define_method(name, implementation)
    yield
  ensure
    singleton.remove_method(name)
    singleton.define_method(name, own_method) if own_method
  end

  # A primeira busca pelo nome não acha nada (a outra pessoa ainda não gravou) e, quando a gravação roda, o
  # registro já existe.
  def first_lookup_misses(klass, &block)
    original = klass.method(:find_by_name_ignoring_case)
    calls = 0
    replacing_class_method(klass, :find_by_name_ignoring_case, ->(name) { (calls += 1) == 1 ? nil : original.call(name) }, &block)
  end
end

module ActionDispatch
  class IntegrationTest
    # `sign_in user` autentica pelo Warden sem passar pela tela de login.
    # Os testes do próprio login usam as rotas reais do Devise (user_session_path).
    include Devise::Test::IntegrationHelpers
  end
end
