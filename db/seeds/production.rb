# Produção: só o superadmin e o usuário system, sem dados de exemplo.
#
# Superadmin (papel admin), a partir das variáveis do .env (veja .env.example):
# - SUPERADMIN_EMAIL: obrigatória;
# - SUPERADMIN_PASSWORD: obrigatória para criar o superadmin (10 caracteres ou mais);
# - SUPERADMIN_NAME: opcional ("Superadmin" se faltar).
# Se o superadmin já existe, o seed só garante o papel admin: não troca a senha nem o nome.
# Sem uma variável obrigatória (ou com ela vazia), o seed falha antes de gravar qualquer coisa.
#
# System: só herda o que fica de contas excluídas: os prompts públicos e de equipe, as equipes,
# categorias, etiquetas e compartilhamentos que elas criaram, e a edição do que elas editaram (os
# prompts privados e os comentários delas são apagados). Papel user e
# senha aleatória, trocada a cada execução: ninguém faz login com ele. Só o User.system_user
# grava o e-mail dele (User::SYSTEM_EMAIL é reservado).

required_env = lambda do |key|
  ENV[key].presence || raise(KeyError, "Falta #{key}: defina essa variável no .env (veja .env.example) para o seed de produção criar o superadmin.")
end

superadmin = User.find_or_initialize_by(email: required_env.call("SUPERADMIN_EMAIL").strip.downcase)
if superadmin.new_record?
  superadmin.name = ENV["SUPERADMIN_NAME"].presence || "Superadmin"
  superadmin.password = required_env.call("SUPERADMIN_PASSWORD")
end
superadmin.role = "admin"
superadmin.save!

system_user = User.system_user
system_user.update!(name: "System", role: "user", password: SecureRandom.base58(24))
