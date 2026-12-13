require "test_helper"

# T1B: o modal de equipes do editor só lista as equipes de quem salva. Uma equipe ligada ao prompt de
# que o autor saiu não aparece nele, então salvar o prompt não pode tirá-la sem aviso: o salvamento só
# mexe nas equipes que a pessoa pode escolher.
class PromptTeamSelectionTest < ActionDispatch::IntegrationTest
  setup do
    token = SecureRandom.hex(4)
    @author = create_user("t1b-autor-#{token}", "T1B Autor")
    team_owner = create_user("t1b-gestor-#{token}", "T1B Gestor")
    @category = Category.create!(name: "Categoria T1B #{token}", color: "#123456", creator: @author, updater: @author)
    @unchecked_team, @new_team, @left_team = %w[Desmarcada Nova Deixada].map do |label|
      Team.create!(name: "Equipe T1B #{label} #{token}", creator: team_owner, updater: team_owner).tap do |team|
        team.team_users.create!(user: team_owner, is_group_mod: true)
        team.team_users.create!(user: @author, is_group_mod: false)
      end
    end
  end

  test "T1B: salvar o prompt não remove equipe de que o autor saiu" do
    prompt = create_team_prompt(@unchecked_team, @left_team)
    leave(@left_team)
    sign_in @author

    # No modal, o autor desmarca uma equipe dele e marca outra. A equipe de que saiu não está no modal.
    patch prompt_path(prompt), params: prompt_params(prompt, team_ids: [ @new_team.id ])

    assert_redirected_to prompt_path(prompt)
    assert_equal [ @left_team.id, @new_team.id ].sort, prompt.reload.team_ids.sort
  end

  test "T1B: o autor que saiu de todas as equipes do prompt continua salvando o prompt" do
    prompt = create_team_prompt(@left_team)
    leave(@left_team)
    sign_in @author

    patch prompt_path(prompt), params: prompt_params(prompt, team_ids: [])

    assert_redirected_to prompt_path(prompt)
    assert_equal "Título T1B editado", prompt.reload.title
    assert_equal [ @left_team.id ], prompt.team_ids
  end

  # Trocar a visibilidade é uma escolha explícita do autor: o prompt deixa de ser de equipe e sai de
  # todas, inclusive das que o modal não lista.
  test "T1B: trocar a visibilidade tira o prompt de todas as equipes, inclusive as de que o autor saiu" do
    prompt = create_team_prompt(@unchecked_team, @left_team)
    leave(@left_team)
    sign_in @author

    patch prompt_path(prompt), params: prompt_params(prompt, team_ids: [], visibility: "public")

    assert_redirected_to prompt_path(prompt)
    assert_empty prompt.reload.team_ids
  end

  # T36 (item da T1B): o modal só lista as equipes do autor. Na equipe de que ele saiu, o caminho é o "Remover
  # visualização" do bloco "Visualização por times", com a regra do servidor (PromptTeamPolicy#destroy?). Nas equipes de
  # que ele participa, continua o modal.
  test "T1B: o autor tira o prompt da equipe de que saiu pelo bloco Visualização por times" do
    prompt = create_team_prompt(@unchecked_team, @left_team)
    leave(@left_team)
    sign_in @author

    get prompt_path(prompt)

    assert_response :success
    remove_left = "form[action='#{prompt_prompt_team_path(prompt, @left_team)}']"
    assert_select ".prompt-team-shares [data-delete-modal-open='delete-prompt-team-#{prompt.id}-#{@left_team.id}']",
                  text: I18n.t("prompts.team_shares.remove_button"), count: 1
    assert_select ".prompt-team-shares #{remove_left}", 1
    assert_select "form[action='#{prompt_prompt_team_path(prompt, @unchecked_team)}']", 0
    # Fora do formulário do prompt (S4) e dentro do v-pre (T2A: o nome da equipe não vira template do Vue).
    assert_select "form[ref='promptForm'] #{remove_left}", 0
    assert_select ".prompt-team-shares-list[v-pre] #{remove_left}", 1

    assert_difference("PromptTeam.count", -1) { delete prompt_prompt_team_path(prompt, @left_team) }

    assert_response :see_other
    assert_redirected_to prompt_path(prompt)
    assert_equal I18n.t("prompts.team_shares.flashes.destroy.success"), flash[:success]
    assert_equal [ @unchecked_team.id ], prompt.reload.team_ids
  end

  # Enquanto a visibilidade for "equipe", o prompt fica em pelo menos uma: na única equipe, o autor vê o aviso e o
  # botão desligado, como quem gerencia a equipe.
  test "T1B: na única equipe do prompt, o autor que saiu vê o aviso e o Remover desligado" do
    prompt = create_team_prompt(@left_team)
    leave(@left_team)
    sign_in @author

    get prompt_path(prompt)

    assert_response :success
    assert_select ".prompt-team-shares form[action='#{prompt_prompt_team_path(prompt, @left_team)}']", 0
    assert_select ".prompt-team-shares button.prompt-team-share-disabled-button[disabled]",
                  text: I18n.t("prompts.team_shares.remove_button"), count: 1
    assert_select ".prompt-team-share-note", text: I18n.t("prompts.team_shares.last_team_notice")
  end

  # Trava: o "Remover" do autor consulta a política de cada equipe, e isso não pode virar uma consulta por equipe.
  test "T1B: o Remover do autor não faz uma consulta a mais por equipe" do
    owner = @unchecked_team.creator
    extra_teams = 2.times.map do |index|
      Team.create!(name: "Equipe T1B Extra #{index} #{SecureRandom.hex(4)}", creator: owner, updater: owner)
    end
    few = create_team_prompt(@unchecked_team, @left_team)
    many = create_team_prompt(@unchecked_team, @left_team, *extra_teams)
    leave(@left_team)
    sign_in @author

    get prompt_path(few)
    few_queries = queries_count { get prompt_path(few) }
    many_queries = queries_count { get prompt_path(many) }

    assert_select ".prompt-team-shares form[action^='/prompts/#{many.to_param}/prompt_teams/']", 3
    assert_equal few_queries, many_queries
  end

  private

  def create_user(handle, name)
    User.create!(email: "#{handle}@example.com", name: name, role: "user", password: "123456", password_confirmation: "123456")
  end

  def create_team_prompt(*teams)
    Prompt.create!(title: "Prompt T1B", description: "Descricao", content: "Conteudo", category: @category,
                   visibility: "team", is_anonymous: false, creator: @author, updater: @author,
                   selected_team_ids_for_validation: teams.map(&:id)).tap do |prompt|
      teams.each { |team| prompt.prompt_teams.create!(team: team, creator: @author) }
    end
  end

  def leave(team)
    team.team_users.find_by!(user: @author).destroy!
  end

  # O que o formulário do editor envia: os campos do prompt e, com visibilidade "equipe", as equipes
  # marcadas no modal.
  def prompt_params(prompt, team_ids:, visibility: "team")
    { prompt: { title: "Título T1B editado", description: prompt.description, content: prompt.content,
                category_id: prompt.category_id, visibility: visibility, is_anonymous: "false",
                team_ids: team_ids.map(&:to_s) } }
  end
end
