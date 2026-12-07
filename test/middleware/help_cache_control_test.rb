require "test_helper"

# T29: o HTML da Ajuda (public/help) não pode herdar o cache de 1 ano dos arquivos de public/.
class HelpCacheControlTest < ActiveSupport::TestCase
  ONE_YEAR = "public, max-age=31556952".freeze

  setup do
    downstream = ->(_env) { [ 200, { "content-type" => "text/html", "cache-control" => ONE_YEAR }, [ "ok" ] ] }
    @middleware = HelpCacheControl.new(downstream)
  end

  test "T29: o HTML e o índice da busca da Ajuda saem com no-cache" do
    %w[/help /help/ /help/prompts/comentarios/ /help/pagefind/pagefind-entry.json].each do |path|
      assert_equal "no-cache", cache_control_for(path), path
    end
  end

  test "T29: os assets com hash da Ajuda e o resto de public/ mantêm o cache longo" do
    %w[/help/_astro/index.Ab12Cd34.css /assets/application-0123abcd.css /404.html /helpers].each do |path|
      assert_equal ONE_YEAR, cache_control_for(path), path
    end
  end

  test "T29: o middleware fica logo antes do ActionDispatch::Static" do
    middlewares = Rails.application.middleware.map(&:klass)

    assert_equal middlewares.index(ActionDispatch::Static) - 1, middlewares.index(HelpCacheControl)
  end

  private

  def cache_control_for(path)
    _status, headers, _body = @middleware.call(Rack::MockRequest.env_for(path))
    headers["cache-control"]
  end
end
