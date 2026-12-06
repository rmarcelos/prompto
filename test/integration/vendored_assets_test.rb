require "test_helper"

# S7 (T18): o editor carregava o Vue de https://unpkg.com/vue@3 (qualquer 3.x novo entrava em
# produção sem aviso e sem SRI), o importmap buscava bootstrap, @popperjs/core e dompurify no jspm
# a cada acesso, e os ícones vinham do jsdelivr. Agora os pacotes ficam em vendor/, com versão
# exata, e saem do próprio app.
class VendoredAssetsTest < ActionDispatch::IntegrationTest
  CDN_URL = %r{unpkg\.com|jspm\.io|jsdelivr\.net|cdnjs\.|//cdn\.}i
  EXTERNAL_URL = %r{\A(?:[a-z]+:)?//}i

  test "S7: o importmap só aponta para arquivos do app, e os pacotes de vendor/javascript têm versão exata" do
    importmap_source = Rails.root.join("config/importmap.rb").read
    assert_no_match CDN_URL, importmap_source

    vendor_dir = Rails.root.join("vendor/javascript").to_s
    versions = importmap_source.scan(/^pin "([^"]+)".*# @(\d+\.\d+\.\d+)$/).to_h
    assert_not_empty versions

    Rails.application.importmap.packages.each do |name, package|
      assert_no_match EXTERNAL_URL, package.path, %(pin "#{name}" aponta para fora do app)

      asset = Rails.application.assets.load_path.find(package.path)
      assert asset, %(pin "#{name}": #{package.path} não existe nos assets)
      in_vendor = asset.path.dirname.to_s == vendor_dir
      next unless in_vendor || versions.key?(name)

      # Um arquivo de gem com o mesmo nome lógico (o bootstrap.js UMD da gem bootstrap) não pode
      # tomar o lugar do vendorizado, e cada arquivo de vendor/ é da versão anotada no pino.
      assert in_vendor, %(pin "#{name}": o arquivo servido é #{asset.path}, não o de vendor/javascript)
      assert versions.key?(name), %(pin "#{name}" sem versão exata)
      assert_match %r{\A// #{Regexp.escape(name)}@#{Regexp.escape(versions[name])} downloaded from },
                   File.open(asset.path, &:readline), %(pin "#{name}": o arquivo não é da versão #{versions[name]})
    end
  end

  test "S7: as páginas do editor não carregam nada de CDN e servem o Vue e os ícones do próprio app" do
    user = User.create!(email: "s7-#{SecureRandom.hex(4)}@example.com", name: "S7 Autor", role: "user",
                        password: "123456", password_confirmation: "123456")
    category = Category.create!(name: "Categoria S7 #{SecureRandom.hex(4)}", color: "#123456", creator: user, updater: user)
    prompt = Prompt.create!(title: "Prompt S7", description: "Descricao", content: "Conteudo", category: category,
                            visibility: "public", is_anonymous: false, creator: user, updater: user)
    sign_in user

    [ new_prompt_path, edit_prompt_path(prompt), prompt_path(prompt) ].each do |path|
      get path
      assert_response :success

      page = Nokogiri::HTML5(response.body)
      urls = page.css("script[src], link[href]").map { |tag| tag["src"] || tag["href"] }
      assert_empty urls.grep(CDN_URL), "#{path} carrega arquivos de CDN"
      assert_empty page.css("script[src]").map { |tag| tag["src"] }.grep(EXTERNAL_URL), "#{path} carrega script de fora do app"

      imports = JSON.parse(page.at_css('script[type="importmap"]').text).fetch("imports")
      assert_empty imports.values.grep(EXTERNAL_URL), "#{path}: o importmap aponta para fora do app"
      assert_equal ActionController::Base.helpers.asset_path("vue.js"), imports["vue"], "#{path}: o Vue não vem de vendor/javascript"
      assert_includes urls, ActionController::Base.helpers.asset_path("bootstrap-icons.css"), "#{path}: os ícones não vêm do app"
    end

    get ActionController::Base.helpers.asset_path("vue.js")
    assert_response :success
    assert_includes response.body, "createApp"

    get ActionController::Base.helpers.asset_path("bootstrap-icons.css")
    assert_response :success
    font_urls = response.body.scan(/url\("([^"]+)"\)/).flatten
    assert_not_empty font_urls
    font_urls.each do |font_url|
      assert_match %r{\A/assets/fonts/bootstrap-icons-\w+\.woff2?\?}, font_url, "fonte dos ícones fora do app"
    end
  end
end
