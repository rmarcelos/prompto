require "test_helper"

# T2A: o editor de prompt monta o Vue usando o próprio DOM de #prompt-form-app como template, compilado no
# navegador. O ERB escapa < e >, mas não {{ }}: texto de usuário escrito nessa raiz fora de um elemento com
# v-pre vira expressão do Vue e roda no navegador de quem abre o prompt (XSS armazenado entre usuários).
# A prova no navegador está no relatório da T2A. Aqui se confere a estrutura do HTML que o servidor manda.
# Todo texto que o usuário controla (nomes de todas as pessoas, categoria, etiquetas, equipes, título,
# descrição, conteúdo e comentário) recebe um {{ }} com o mesmo @token, e:
# - todo nó de texto da raiz com o @token fica dentro de um elemento [v-pre] (a varredura não depende de
#   lista: texto de usuário novo fora de v-pre faz o teste falhar);
# - cada campo listado aparece de fato como texto (o teste não passa por omissão);
# - nenhum elemento dentro de um [v-pre] usa diretiva do Vue (ela pararia de funcionar);
# - nenhuma diretiva do Vue recebe texto de usuário no valor (o valor de diretiva é expressão).
# Atributos comuns ficam de fora: o Vue 3 não interpola atributo estático (ex.: o value de input#prompt_title).
class PromptEditorTemplateInjectionTest < ActionDispatch::IntegrationTest
  PASSWORD = "123456".freeze
  # :attr, @evento, #slot, v-* (menos o próprio v-pre) e ref.
  VUE_DIRECTIVE = /\A(?:[:@#]|v-(?!pre\z)|ref\z)/

  setup do
    @token = SecureRandom.hex(4)
    @author = create_user("user", "autor")
    @commenter = create_user("user", "comentarista")
    @viewer = create_user("user", "leitor")
    @admin = create_user("admin", "admin")
    @category = Category.create!(name: payload("categoria"), creator: @admin, updater: @admin)
    # "tag-a" e não "etiqueta-a": o nome da etiqueta tem no máximo Tag::NAME_MAX_LENGTH (30) caracteres.
    @tags = %w[tag-a tag-b].map { |field| Tag.create!(name: payload(field), creator: @admin, updater: @admin) }
    @prompt = Prompt.create!(prompt_attributes(visibility: "public").merge(tags: @tags))
    @prompt.comments.create!(content: "<p>#{payload('comentario')}</p>", creator: @commenter, updater: @commenter)
  end

  test "T2A: quem só lê o prompt recebe o texto de usuário dentro de [v-pre]" do
    sign_in @viewer

    get prompt_path(@prompt)

    assert_response :success
    assert_user_text_protected "descricao", "conteudo", "categoria", "comentario", "comentarista"
  end

  test "T2A: o admin recebe o título (modal de exclusão) e os nomes das equipes dentro de [v-pre]" do
    teams = %w[equipe-a equipe-b].map { |field| create_team(payload(field)) }
    team_prompt = Prompt.new(prompt_attributes(visibility: "team").merge(tags: @tags))
    teams.each { |team| team_prompt.prompt_teams.build(team: team, creator: @author) }
    team_prompt.save!
    sign_in @admin

    get prompt_path(@prompt)

    assert_response :success
    assert_user_text_protected "titulo", "descricao", "conteudo", "categoria", "comentario", "comentarista"

    get prompt_path(team_prompt)

    assert_response :success
    assert_user_text_protected "equipe-a", "equipe-b"
  end

  test "T2A: o autor, no modo de edição, recebe o próprio texto e os comentários dentro de [v-pre]" do
    sign_in @author

    get prompt_path(@prompt)

    assert_response :success
    assert_user_text_protected "descricao", "conteudo", "categoria", "comentario", "comentarista"

    get edit_prompt_path(@prompt)

    assert_response :success
    assert_user_text_protected "descricao", "conteudo", "categoria", "comentario", "comentarista"
  end

  test "T2A: o formulário devolvido com erro (422) recebe o texto enviado dentro de [v-pre]" do
    tag_ids = @tags.map(&:id)
    sign_in @author

    post prompts_path, params: { prompt: prompt_attributes(title: "", visibility: "public")
                                           .except(:creator, :updater).merge(tag_ids: tag_ids) }

    assert_response :unprocessable_entity
    assert_user_text_protected "descricao", "conteudo"

    patch prompt_path(@prompt), params: { prompt: { title: "", description: payload("descricao-nova"), tag_ids: tag_ids } }

    assert_response :unprocessable_entity
    assert_user_text_protected "descricao-nova", "conteudo", "categoria", "comentario", "comentarista"
  end

  # T34: quem escreveu o comentário recebe o formulário de edição com o texto dele, e o autor do prompt, os botões de
  # fixar. O HTML que volta por JSON (comments_section_html) entra na página depois da montagem do Vue, mas segue a
  # mesma regra: a seção inteira com v-pre, e nada de diretiva do Vue dentro dela.
  test "T34: o formulário de edição, o selo de fixado e a seção devolvida por JSON ficam dentro de [v-pre]" do
    comment = @prompt.comments.first
    @prompt.update!(pinned_comment: comment)

    [ @commenter, @author ].each do |user|
      sign_in user
      get prompt_path(@prompt)

      assert_response :success
      assert_user_text_protected "comentario", "comentarista"
      sign_out user
    end

    sign_in @commenter
    patch prompt_comment_path(@prompt, comment), params: { comment: { content: "<p>#{payload('comentario-editado')}</p>" } }, as: :json

    assert_response :success
    section = Nokogiri::HTML5.fragment(response.parsed_body["comments_section_html"]).at_css("#comments-section")
    assert section, "seção de comentários não encontrada no JSON"
    assert section.key?("v-pre"), "a seção devolvida por JSON precisa de v-pre"
    assert_includes section.text, payload("comentario-editado")
    assert_includes section.text, payload("comentarista")
    assert_empty section.css("*").select { |element| vue_directives(element).any? }.map { |element| element_label(element) },
                 "diretiva do Vue na seção devolvida por JSON"
  end

  # B4 (T30): o combobox cria categoria pelo editor. O nome digitado, o rótulo "Criar categoria “…”" e os nomes
  # da lista são montados no navegador, fora do HTML do servidor: aqui se confere que o template do combobox só
  # os recebe por v-text (sem {{ }} nem v-html). A prova com {{ 1+1 }} e <b> no navegador está no relatório.
  test "B4: o combobox de categoria mostra os nomes e a opção de criar só por v-text" do
    sign_in @author

    get new_prompt_path

    assert_response :success
    root = editor_root
    combobox = root.at_css(".category-combobox")
    assert combobox, "combobox de categoria não encontrado"
    assert_includes root["data-categories"], payload("categoria")
    assert_empty combobox.xpath(".//text()").map(&:content).grep(/\{\{/), "{{ }} no template do combobox"
    assert_empty combobox.css("[v-html]").map { |element| element_label(element) }, "v-html no combobox"
    assert_equal %w[category.name createCategoryLabel], combobox.css("li span").map { |span| span["v-text"] }
  end

  # B4 (T31): o modal de etiquetas busca e cria etiqueta. O texto buscado, o rótulo "Criar etiqueta “…”" e os nomes
  # da lista são montados no navegador, fora do HTML do servidor: aqui se confere que o template do modal só os
  # recebe por v-model e v-text (sem {{ }} nem v-html). A prova com {{ 1+1 }} e <b> no navegador está no relatório.
  test "B4: o modal de etiquetas mostra a busca, os nomes e a opção de criar só por v-model e v-text" do
    sign_in @author

    get edit_prompt_path(@prompt)

    assert_response :success
    root = editor_root
    modal = root.at_css("[aria-labelledby=tag-modal-title]")
    assert modal, "modal de etiquetas não encontrado"
    assert_includes root["data-available-tags"], payload("tag-a")
    assert_empty modal.xpath(".//text()").map(&:content).grep(/\{\{/), "{{ }} no template do modal de etiquetas"
    assert_empty modal.css("[v-html]").map { |element| element_label(element) }, "v-html no modal de etiquetas"
    assert_equal "tagQuery", modal.at_css("input[type=search]")&.[]("v-model")
    assert_equal %w[tag.name createTagLabel], modal.css(".team-check-label").map { |span| span["v-text"] }
  end

  private

  # Um texto com {{ }} por campo. No navegador, sem v-pre, o Vue tentaria chamar t2a(...).
  # Minúsculo de propósito: Tag grava o nome em minúsculas.
  def payload(field) = "{{ t2a('#{field}-#{@token}') }}"

  def prompt_attributes(visibility:, title: payload("titulo"))
    { title: title, description: payload("descricao"), content: "<p>#{payload('conteudo')}</p>",
      category_id: @category.id, visibility: visibility, is_anonymous: false, creator: @author, updater: @author }
  end

  def create_user(role, field)
    User.create!(email: "t2a-#{field}-#{SecureRandom.hex(4)}@example.com", name: payload(field), role: role,
                 password: PASSWORD, password_confirmation: PASSWORD)
  end

  def create_team(name)
    Team.create!(name: name, creator: @author, updater: @author).tap do |team|
      team.team_users.create!(user: @author, is_group_mod: true)
    end
  end

  def editor_root
    root = Nokogiri::HTML5(response.body).at_css("#prompt-form-app")
    assert root, "raiz do Vue (#prompt-form-app) não encontrada"
    root
  end

  def assert_user_text_protected(*fields)
    root = editor_root
    user_texts = root.xpath(".//text()").select { |node| node.content.include?(@token) }

    fields.each do |field|
      assert user_texts.any? { |node| node.content.include?(payload(field)) },
             "o texto de \"#{field}\" deveria aparecer como texto dentro da raiz do Vue"
    end

    unprotected = user_texts.reject { |node| inside_v_pre?(node, root) }
    assert_empty unprotected.map { |node| "#{element_label(node.parent)} #{node.content.strip}" },
                 "texto de usuário fora de [v-pre] dentro da raiz do Vue"

    directives_inside_v_pre = root.css("[v-pre], [v-pre] *").select { |element| vue_directives(element).any? }
    assert_empty directives_inside_v_pre.map { |element| element_label(element) },
                 "diretiva do Vue dentro de [v-pre] não funciona"

    user_text_in_directives = root.css("*").flat_map { |element| vue_directives(element) }
                                  .select { |attribute| attribute.value.include?(@token) }
    assert_empty user_text_in_directives.map(&:name), "texto de usuário no valor de diretiva do Vue"
  end

  def inside_v_pre?(node, root)
    node.ancestors.take_while { |ancestor| ancestor != root }.any? { |ancestor| ancestor.key?("v-pre") }
  end

  def vue_directives(element)
    element.attribute_nodes.select { |attribute| attribute.name.match?(VUE_DIRECTIVE) }
  end

  def element_label(element)
    css_class = element["class"]
    css_class ? %(<#{element.name} class="#{css_class}">) : "<#{element.name}>"
  end
end
