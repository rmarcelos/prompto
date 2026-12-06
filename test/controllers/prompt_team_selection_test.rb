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
