require "test_helper"

# S4 (T10): o formulário do prompt não pode ter outro formulário dentro.
# O HTML não permite formulário aninhado: o navegador ignora a tag do formulário interno e
# junta os campos dele (_method=delete e o token dele) ao formulário do prompt. O Rack fica
# com o último _method, e o "Salvar" vira DELETE /prompts/:uuid (422 pelo token CSRF).
class PromptEditorFormTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @author = create_user("s4-autor-#{token}", "S4 Autor")
    @team_manager = create_user("s4-gestor-#{token}", "S4 Gestor")
    category = Category.create!(name: "Categoria S4 #{token}", color: "#123456", creator: @author, updater: @author)
    @kept_team = Team.create!(name: "Equipe S4 Mantida #{token}", creator: @author, updater: @author)
    @unchecked_team = Team.create!(name: "Equipe S4 Desmarcada #{token}", creator: @author, updater: @author)
    @kept_team.team_users.create!(user: @author, is_group_mod: true)
    @unchecked_team.team_users.create!(user: @author, is_group_mod: true)
    @unchecked_team.team_users.create!(user: @team_manager, is_group_mod: true)

    @prompt = Prompt.create!(title: "Prompt S4 #{token}", description: "Descricao", content: "Conteudo", category: category,
                             visibility: "team", is_anonymous: false, creator: @author, updater: @author,
                             selected_team_ids_for_validation: [ @kept_team.id, @unchecked_team.id ])
    @prompt.prompt_teams.create!(team: @kept_team, creator: @author)
    @prompt.prompt_teams.create!(team: @unchecked_team, creator: @author)
  end

  test "S4: o editor de um prompt de equipe com 2 equipes não tem formulário dentro de outro" do
    [ @author, @team_manager ].each do |user|
      sign_in user
      get prompt_path(@prompt)

      assert_response :success
      # O parser HTML4 mantém a tag aninhada na árvore; o HTML5 faria como o navegador e a esconderia.
      nested_form_actions = Nokogiri::HTML4(response.body).css("form form").map { |form| form["action"] }
      assert_empty nested_form_actions, "formulário aninhado na página vista por #{user.name}"

      sign_out user
    end
  end

  test "S4: autor remove equipe pelo modal; gestor que não é autor remove pelo bloco fora do formulário" do
    remove_team_form = "form[action='#{prompt_prompt_team_path(@prompt, @unchecked_team)}']"

    sign_in @author
    get prompt_path(@prompt)

    assert_response :success
    assert_select remove_team_form, count: 0
    assert_select "button.prompt-team-shares-edit", text: I18n.t("prompts.editor.team_modal.title")
    assert_includes response.body, '@click="openTeamModal"'

    sign_out @author
    sign_in @team_manager
    get prompt_path(@prompt)

    assert_response :success
    assert_select remove_team_form, count: 1
    assert_select "form[ref='promptForm'] #{remove_team_form}", count: 0
  end

  test "S4: salvar prompt de equipe com 2 equipes grava as alterações" do
    sign_in @author

    with_forgery_protection do
      get prompt_path(@prompt)
      assert_response :success

      # O autor edita o título e desmarca uma equipe no modal; o Vue preenche visibilidade,
      # equipes e etiquetas nos campos ocultos, e o navegador envia o formulário via POST.
      fields = browser_submitted_fields(response.body).filter_map do |name, value|
        next if name.match?(/\Aprompt\[(visibility|team_ids|tag_ids)\]/)

        [ name, name == "prompt[title]" ? "Título editado S4" : value ]
      end
      fields += [ [ "prompt[visibility]", "team" ], [ "prompt[team_ids][]", @kept_team.id.to_s ] ]

      post prompt_path(@prompt), params: URI.encode_www_form(fields),
                                 headers: { "CONTENT_TYPE" => "application/x-www-form-urlencoded" }
    end

    assert_redirected_to prompt_path(@prompt)
    assert Prompt.exists?(@prompt.id), "o prompt foi apagado ao salvar"
    assert_equal "Título editado S4", @prompt.reload.title
    assert_equal [ @kept_team.id ], @prompt.team_ids
  end

  private

  def create_user(handle, name)
    User.create!(email: "#{handle}@example.com", name: name, role: "user", password: "123456", password_confirmation: "123456")
  end

  # Pares [nome, valor] que o navegador envia ao submeter o formulário do prompt, na ordem do
  # documento. O Nokogiri::HTML5 monta a árvore como o navegador: se houver formulário aninhado,
  # a tag interna é ignorada e os campos dela passam a pertencer ao formulário do prompt.
  def browser_submitted_fields(html)
    prompt_form = Nokogiri::HTML5(html).at_css("form[ref='promptForm']")

    prompt_form.css("input[name], textarea[name]").filter_map do |field|
      next if field.ancestors("form").first != prompt_form
      next if %w[submit button checkbox radio].include?(field["type"])

      [ field["name"], field.name == "textarea" ? field.text : field["value"].to_s ]
    end
  end

  # Os tokens CSRF por formulário só são gerados e conferidos com a proteção ligada.
  def with_forgery_protection
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = original
  end
end
