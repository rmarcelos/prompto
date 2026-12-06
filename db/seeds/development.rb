# Desenvolvimento: dados de exemplo. Todas as contas usam a mesma senha (lista no README).
# Idempotente: bin/rails db:seed pode rodar quantas vezes for preciso.
password = "prompto-dev-123"

# O system só herda o que fica de contas excluídas: os prompts públicos e de equipe, as equipes,
# categorias, etiquetas e compartilhamentos que elas criaram, e a edição do que elas editaram (os
# prompts privados e os comentários delas são apagados). Papel user, senha aleatória que ninguém
# conhece e nenhuma equipe.
# Só o User.system_user grava o e-mail dele (User::SYSTEM_EMAIL é reservado).
system_user = User.system_user
system_user.update!(name: "System", role: "user", password: SecureRandom.base58(24))
system_user.team_users.destroy_all

users = [
  { email: "admin@prompto.local", name: "Administrador", role: "admin" },
  { email: "moderator@prompto.local", name: "Moderador", role: "moderator" },
  { email: "user@prompto.local", name: "Usuário Base", role: "user" },
  # Autores e favoritos do ranking
  { email: "ana@prompto.local", name: "Ana Insights", role: "user" },
  { email: "bruno@prompto.local", name: "Bruno Builder", role: "user" },
  { email: "carla@prompto.local", name: "Carla Copy", role: "user" },
  { email: "diego@prompto.local", name: "Diego Dados", role: "user" },
  { email: "elisa@prompto.local", name: "Elisa Engenho", role: "user" },
  { email: "fabio@prompto.local", name: "Fabio Fluxo", role: "user" }
].to_h do |attributes|
  user = User.find_or_initialize_by(email: attributes[:email])
  user.update!(attributes.merge(password: password))
  [ user.email, user ]
end

admin = users.fetch("admin@prompto.local")
moderator = users.fetch("moderator@prompto.local")
member = users.fetch("user@prompto.local")

categories = [
  { name: "Produtividade", color: "#2563eb" },
  { name: "Marketing", color: "#dc2626" },
  { name: "Desenvolvimento", color: "#059669" }
].to_h do |attributes|
  category = Category.find_or_initialize_by(name: attributes[:name])
  category.update!(attributes.merge(creator: admin, updater: admin))
  [ category.name, category ]
end

tags = [
  { name: "gpt", color: "#7c3aed" },
  { name: "copywriting", color: "#ea580c" },
  { name: "rails", color: "#be123c" }
].to_h do |attributes|
  tag = Tag.find_or_initialize_by(name: attributes[:name])
  tag.update!(attributes.merge(creator: admin, updater: admin))
  [ tag.name, tag ]
end

# Equipes de exemplo criadas e moderadas pelo admin
[ "Equipe Alpha", "Equipe Beta", "Equipe Gamma", "Equipe Teste", "Equipe Demo" ].each do |name|
  team = Team.find_or_initialize_by(name: name)
  team.update!(creator: admin, updater: admin)
  TeamUser.find_or_initialize_by(team: team, user: admin).update!(is_group_mod: true)
end

product_team = Team.find_or_initialize_by(name: "Equipe Produto")
product_team.update!(creator: admin, updater: admin)

{ admin => true, moderator => true, member => false }.each do |user, is_group_mod|
  TeamUser.find_or_initialize_by(team: product_team, user: user).update!(is_group_mod: is_group_mod)
end

public_prompt = Prompt.find_or_initialize_by(title: "Checklist para refinar um prompt")
public_prompt.update!(
  description: "Estrutura base para revisar clareza, contexto e formato de resposta.",
  content: "Analise este prompt, identifique ambiguidades e reescreva em formato objetivo.",
  category: categories.fetch("Produtividade"),
  visibility: "public",
  is_anonymous: false,
  creator: admin,
  updater: admin
)

team_prompt = Prompt.find_or_initialize_by(title: "Plano de rollout interno")
team_prompt.selected_team_ids_for_validation = [ product_team.id ]
team_prompt.update!(
  description: "Prompt privado para documentar um rollout entre membros do time.",
  content: "Crie um plano de rollout com riscos, dependências, checklist e responsáveis.",
  category: categories.fetch("Desenvolvimento"),
  visibility: "team",
  is_anonymous: false,
  creator: moderator,
  updater: moderator
)

PromptTeam.find_or_create_by!(prompt: team_prompt, team: product_team) do |prompt_team|
  prompt_team.creator = moderator
end

{ public_prompt => %w[gpt copywriting], team_prompt => %w[gpt rails] }.each do |prompt, tag_names|
  tag_names.each { |tag_name| PromptTag.find_or_create_by!(prompt: prompt, tag: tags.fetch(tag_name)) }
end

comment = Comment.find_or_initialize_by(prompt: public_prompt, creator: member)
comment.update!(content: "Esse prompt funciona melhor quando o contexto do público-alvo é incluído.", updater: member)

Comment.find_or_initialize_by(prompt: public_prompt, creator: admin)
  .update!(content: "Boa observação. Também vale pedir formato de saída logo no início.", updater: admin)

Favorite.find_or_create_by!(prompt: public_prompt, user: member)
PromptUsage.find_or_create_by!(prompt: public_prompt, user: member)

public_prompt.update_columns(
  favorites_count: public_prompt.favorites.count,
  uses_count: public_prompt.prompt_usages.count,
  pinned_comment_id: comment.id
)

ranking_prompts = {
  "ana@prompto.local" => {
    title: "Framework de campanha omnichannel",
    description: "Prompt para estruturar campanhas com foco em canais, metas e experimentos.",
    content: "Monte um plano de campanha omnichannel com objetivos, canais, copies-base e indicadores.",
    favorite_emails: %w[bruno@prompto.local carla@prompto.local diego@prompto.local elisa@prompto.local fabio@prompto.local]
  },
  "bruno@prompto.local" => {
    title: "Checklist de refatoração Rails",
    description: "Prompt para revisar acoplamento, queries e responsabilidades de serviços.",
    content: "Analise este trecho Rails e proponha um plano de refatoração com foco em consultas, responsabilidades e testes.",
    favorite_emails: %w[ana@prompto.local carla@prompto.local diego@prompto.local elisa@prompto.local]
  },
  "carla@prompto.local" => {
    title: "Sequência de email para ativação",
    description: "Prompt para criar uma cadência de ativação com gatilhos e CTAs.",
    content: "Crie uma sequência de emails de ativação com assunto, corpo e CTA para três segmentos.",
    favorite_emails: %w[ana@prompto.local bruno@prompto.local diego@prompto.local]
  },
  "diego@prompto.local" => {
    title: "Resumo executivo de indicadores",
    description: "Prompt para transformar métricas em um resumo objetivo para liderança.",
    content: "Transforme estes indicadores em um resumo executivo com tendências, alertas e próximos passos.",
    favorite_emails: %w[ana@prompto.local bruno@prompto.local]
  }
}

ranking_prompts.each do |creator_email, attributes|
  creator = users.fetch(creator_email)
  prompt = Prompt.find_or_initialize_by(title: attributes[:title])
  prompt.update!(
    description: attributes[:description],
    content: attributes[:content],
    category: categories.fetch("Marketing"),
    visibility: "public",
    is_anonymous: false,
    creator: creator,
    updater: creator
  )

  attributes[:favorite_emails].each do |favorite_email|
    Favorite.find_or_create_by!(prompt: prompt, user: users.fetch(favorite_email))
  end

  prompt.update_columns(favorites_count: prompt.favorites.count, uses_count: prompt.prompt_usages.count)
end
