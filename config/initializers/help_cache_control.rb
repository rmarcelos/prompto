# T29: a Ajuda (/help) é o site estático gerado de docs/ e copiado para public/help. O
# ActionDispatch::Static serve tudo de public/ com o mesmo cache-control de
# config.public_file_server.headers, que em produção é de 1 ano. Os arquivos de /help/_astro/ têm
# hash no nome e podem ficar 1 ano. O HTML e o índice da busca (/help/pagefind/pagefind-entry.json)
# têm nome fixo: com 1 ano de cache, depois de um deploy o navegador mostraria a Ajuda velha,
# apontando para CSS e JS que não existem mais. Este middleware manda revalidar todo o resto de
# /help (no-cache: o navegador guarda, mas confere com o servidor e recebe 304 se nada mudou).
#
# Fica num initializer, e não em lib/ com config.middleware no production.rb, porque o production.rb
# roda antes dos autoloaders e lib/ é carregada pelo Zeitwerk. A outra saída seria pôr o arquivo em
# lib/middleware, incluir "middleware" no ignore: do autoload_lib e dar require nele, mas isso mexe
# no config/application.rb para uma classe de 15 linhas. Vale em todos os ambientes: fora de /help
# não muda nada.
class HelpCacheControl
  HELP_PATH = %r{\A/help(?:/|\z)}
  HASHED_ASSETS_PATH = %r{\A/help/_astro/}

  def initialize(app)
    @app = app
  end

  def call(env)
    # Lido antes de chamar o app: quem vem depois na pilha pode mudar o PATH_INFO do env.
    path = env["PATH_INFO"].to_s
    status, headers, body = @app.call(env)
    headers["cache-control"] = "no-cache" if path.match?(HELP_PATH) && !path.match?(HASHED_ASSETS_PATH)
    [ status, headers, body ]
  end
end

Rails.application.config.middleware.insert_before ActionDispatch::Static, HelpCacheControl
