# Prompto

Aplicação Rails 8 com Propshaft, Turbo, Vue 3 via CDN, PostgreSQL e ActiveStorage.

## Requisitos

- Ruby conforme [.ruby-version](.ruby-version)
- PostgreSQL 17+
- libvips 8.13+
- Docker com o Compose v2 (`docker compose`) para execução containerizada
- Node.js 22.23.4+ só para editar a [Ajuda](#ajuda-help) fora do Docker

## Windows e fim de linha

O `.gitattributes` força LF em todos os arquivos de texto, no repositório e na cópia de trabalho. Scripts `bin/*` com CRLF quebram dentro do Docker (`/usr/bin/env: 'ruby\r'`). No Windows, configure também o repositório:

```sh
git config core.autocrlf false
```

Para conferir (no Git Bash ou no WSL), este comando não deve listar nada:

```sh
git ls-files --eol | grep -E 'crlf|mixed'
```

Se o clone é anterior a essa regra e ainda lista arquivos, faça commit e push do seu trabalho e clone o repositório de novo. Nesse clone antigo, use `git -c core.autocrlf=true status` para ver só as mudanças reais e adicione apenas esses arquivos (não use `git commit -a`, que gravaria todos os arquivos em CRLF). `git add --renormalize .` não resolve esse caso: ele corrige o índice, mas não os arquivos no disco.

## Ambiente local sem Docker

Configure as variáveis de banco conforme necessário:

```sh
export POSTGRES_HOST=localhost
export POSTGRES_DB=prompto_development
export POSTGRES_TEST_DB=prompto_test
export POSTGRES_USER=postgres
export POSTGRES_PASSWORD=postgres
```

Depois rode:

```sh
bundle install
bin/rails db:prepare
bin/dev
```

Se o banco de desenvolvimento ou o de teste ainda não tem schema, o `db:prepare` carrega o schema e roda o seed de desenvolvimento ([contas](#contas-de-desenvolvimento)).

## Docker

O `docker-compose.yml` sobe o PostgreSQL e o app em modo de desenvolvimento, em `http://localhost:3000`:

```sh
docker compose up
```

Na primeira vez, o `up` constrói a imagem sozinho. Use `docker compose up --build` só quando o `Dockerfile` ou o `Gemfile.lock` mudarem: o código entra por um volume, então um `--build` a cada mudança de código só reinstala gems à toa.

Na subida, o serviço `web`:

1. completa as gems do volume `bundle_cache` (`bundle check || bundle install`), o que só demora quando o `Gemfile.lock` muda;
2. roda `bin/rails db:prepare`, que cria os bancos de desenvolvimento e de teste e, se algum deles ainda não tem schema, carrega o schema e roda o seed de desenvolvimento;
3. inicia o servidor com `bin/dev`.

Depois de mudar o `Gemfile.lock`, rode `docker compose run --rm web bundle install` (ou um `docker compose up`) antes de outros `docker compose run`; senão eles param com "Could not find gem".

A versão do Ruby fica em quatro lugares, que mudam juntos: `.ruby-version`, a linha `ruby` do `Gemfile`, o `ARG RUBY_VERSION` do `Dockerfile` e o `RUBY VERSION` do `Gemfile.lock`. O lock só muda com `bundle update --ruby`, porque o Bundler 2.4.10 não atualiza o `RUBY VERSION` de nenhum outro jeito. Para trocar a versão, edite os três primeiros, rode `docker compose build web` e depois `docker compose run --rm web bundle update --ruby`. Sempre que a versão mudar (por você ou num pull), rode `docker compose build web` antes de qualquer `docker compose run` e antes de um `docker compose up` sem `--build`: com a imagem antiga, eles param com "Your Ruby version is ..., but your Gemfile specified ...". Numa troca de patch dentro da mesma série (3.4.x → 3.4.y), as gems do volume `bundle_cache` continuam valendo e não precisam ser reinstaladas.

Quando os dois bancos já têm schema, o `db:prepare` só roda as migrações. Para refazer os dados de exemplo:

```sh
docker compose run --rm web bin/rails db:seed    # idempotente: recria o que falta e volta as senhas para prompto-dev-123
docker compose stop web                          # o db:reset falha (PG::ObjectInUse) com o app de pé
docker compose run --rm web bin/rails db:reset   # apaga e recria os bancos de desenvolvimento e de teste
```

### Variáveis

O Compose lê estas variáveis do ambiente ou de um arquivo `.env` na raiz (ignorado pelo Git). O `.env.example` traz as variáveis de produção: não o copie para o `.env` de desenvolvimento.

| Variável | Padrão | Uso |
|---|---|---|
| `WEB_PORT` | `3000` | porta do app no host |
| `POSTGRES_DB` | `prompto_development` | banco de desenvolvimento |
| `POSTGRES_TEST_DB` | `prompto_test` | banco de teste |
| `POSTGRES_USER` e `POSTGRES_PASSWORD` | `postgres` e `postgres` | usuário do PostgreSQL |

Por exemplo, para usar a porta 3001:

```sh
WEB_PORT=3001 docker compose up              # bash
$env:WEB_PORT = "3001"; docker compose up    # PowerShell
```

### Portões de qualidade no Docker

```sh
docker compose run --rm -e RAILS_ENV=test web bin/rails db:prepare test
docker compose run --rm web bin/rubocop
docker compose run --rm web bin/brakeman --no-pager
docker compose run --rm web bin/bundler-audit
```

O banco de teste não recebe seed: os testes usam fixtures.

O `bin/brakeman` (o mesmo do CI) roda com `--ensure-latest`: quando sai uma versão nova do Brakeman, ele para com código 5 e a mensagem "is not the latest version", sem analisar nada. Nesse caso, atualize a gem (`docker compose run --rm web bundle update --conservative brakeman`, que só muda o `Gemfile.lock`) e, até a atualização entrar, use `docker compose run --rm web bundle exec brakeman --no-pager`. Código 3 é outra coisa: a análise rodou e achou avisos.

## Ajuda (`/help`)

A Ajuda é um site estático feito com [Starlight](https://starlight.astro.build) (Astro), na pasta `docs/`. As páginas são arquivos Markdown em `docs/src/content/docs/`: cada pasta é uma seção do menu lateral (as seções ficam em `docs/astro.config.mjs`), e a ordem das páginas dentro da seção vem do `sidebar.order` de cada uma. Nos links entre páginas, use o caminho completo, com `/help/` na frente (por exemplo, `/help/conta/perfil/`).

### Escrever as páginas

Com Node.js 22.23.4 ou mais novo (o mínimo do Astro):

```sh
cd docs
npm install
npm run dev    # http://localhost:4321/help/, recarrega a página ao salvar
```

A busca só funciona no site gerado. Para conferir o site como ele vai ficar, rode `npm run build` (o mesmo comando do CI, que quebra se uma página tiver erro) e depois `npm run preview`.

### Como a Ajuda chega em `/help`

- **Produção:** o estágio `docs` do `Dockerfile` roda `npm ci && npm run build` em `docs/` e copia o site gerado para `public/help` na imagem. O Rails serve esses arquivos como estáticos (`ActionDispatch::Static`), sem login e sem rota: `/help` e `/help/` abrem `public/help/index.html`. Os arquivos de `public/` saem com cache de 1 ano, mas o de `/help` é exceção: o middleware de `config/initializers/help_cache_control.rb` manda `no-cache` em tudo de `/help`, menos em `/help/_astro/` (que tem hash no nome), para que um deploy não deixe a Ajuda velha no navegador.
- **Desenvolvimento (`docker compose up`):** `public/help` não vem no repositório (está no `.gitignore`), e sem ele o link **Ajuda** do app dá 404. Para ver a Ajuda dentro do app, gere o site lá com o mesmo estágio do `Dockerfile` (não precisa de Node no computador):

  ```sh
  docker build --target docs-dist --output public/help .
  ```

  Rode de novo depois de mudar as páginas. O comando sobrescreve os arquivos, mas não apaga os que saíram: se você renomear ou apagar uma página, apague `public/help` antes.

## Seeds

O `db/seeds.rb` carrega o seed do ambiente: `db/seeds/development.rb` ou `db/seeds/production.rb`. Em `test` ele não faz nada.

### Contas de desenvolvimento

O seed de desenvolvimento cria estas contas, todas com a senha `prompto-dev-123`:

| E-mail | Papel |
|---|---|
| `admin@prompto.local` | admin |
| `moderator@prompto.local` | moderator |
| `user@prompto.local` | user |
| `ana@`, `bruno@`, `carla@`, `diego@`, `elisa@` e `fabio@prompto.local` | user (autores e favoritos do ranking) |

Ele também cria categorias, etiquetas, equipes, prompts, comentários e favoritos de exemplo. O usuário `system@app.local` (papel user) só existe para herdar o que fica de contas excluídas: os prompts públicos e de equipe, as equipes, categorias, etiquetas e compartilhamentos que elas criaram, e a edição do que elas editaram. Os prompts privados e os comentários delas são apagados. A senha dele é aleatória e ninguém faz login com ele.

### Produção

Em produção, o seed cria só o superadmin, com papel admin, e o usuário `system`, sem dados de exemplo. Ele lê do `.env` (veja o `.env.example`):

- `SUPERADMIN_EMAIL`: obrigatória;
- `SUPERADMIN_PASSWORD`: obrigatória enquanto o superadmin não existe, com 10 caracteres ou mais;
- `SUPERADMIN_NAME`: opcional (padrão `Superadmin`).

Se falta uma variável obrigatória, ou ela está vazia, o seed para com a mensagem `Falta SUPERADMIN_...` antes de gravar qualquer coisa. Se o superadmin já existe, o seed só garante o papel admin: não troca a senha nem o nome. A cada execução, o `system` volta ao papel user e recebe uma nova senha aleatória.

O `db:prepare` da imagem de produção só roda o seed quando o banco ainda não tem schema. Se essa primeira execução falhar, corrija o `.env` e rode `bin/rails db:seed`: nas subidas seguintes o schema já existe e o seed não roda de novo.

## ActiveStorage e S3

Desenvolvimento e testes usam storage local. Produção usa S3 por padrão com:

```sh
export ACTIVE_STORAGE_SERVICE=amazon
export AWS_ACCESS_KEY_ID=...
export AWS_SECRET_ACCESS_KEY=...
export AWS_REGION=us-east-1
export AWS_S3_BUCKET=prompto-production
```

As imagens de perfil são armazenadas via ActiveStorage e renderizadas por URLs assinadas do Rails.

## Qualidade

```sh
bin/rails test
bin/rubocop
bin/brakeman --no-pager
bin/bundler-audit
```

No Docker, use os comandos de [Portões de qualidade no Docker](#portões-de-qualidade-no-docker). Se o `bin/brakeman` sair com código 5 ("is not the latest version"), a análise não rodou: veja a nota nessa seção.

## Contribuindo

### Branches

O trabalho é dividido em fases, e cada fase em tarefas com ID `T<nn>` (ex.: `T12`). Cada fase tem uma branch própria, criada a partir da `main` atualizada, no formato `fase/F<n>-<slug>`:

```sh
git switch main
git pull
git switch -c fase/F1-seguranca
```

### Commits

Um commit por tarefa, com a mensagem `T<nn>: <resumo>`. O resumo começa com um verbo no presente, na 3ª pessoa, como se completasse a frase "este commit...", em minúscula e sem ponto final:

```text
T02: normaliza fim de linha para LF
T12: restringe users#destroy a admin
```

Ajustes pedidos na revisão não ficam como commit separado: entram como `fixup!` do commit da tarefa e são juntados a ele antes do merge.

```sh
git commit --fixup=<hash do commit da tarefa>
git rebase --autosquash main
```

O `--autosquash` sem `-i` exige Git 2.44 ou mais novo. Em versões anteriores, use `GIT_SEQUENCE_EDITOR=: git rebase -i --autosquash main`.

Se a branch da fase já está no remoto, o rebase reescreve o histórico dela: publique com `git push --force-with-lease`. Isso vale só para a branch da fase. Na `main`, nunca use `push --force`. Nunca pule os hooks com `--no-verify`.

### PR da fase

Quando todas as tarefas da fase estiverem concluídas, abra um PR da branch da fase para a `main` com:

- um resumo da fase;
- a lista de tarefas, uma por linha, com o ID e o resumo;
- o link (arquivo e linha) de cada teste de regressão. Esses testes levam no nome o ID do achado (o problema corrigido), como `test "S4: salvar prompt de equipe não o apaga"`. Para rodar um deles sozinho: `bin/rails test <arquivo>:<linha>`.

O PR só entra na `main` se os comandos da seção [Qualidade](#qualidade) passarem sem nenhum problema novo em relação à `main`: falha de teste, ofensa do RuboCop, aviso do Brakeman ou gem vulnerável. Faça o merge sem squash, para que cada tarefa continue sendo um commit na `main`.
