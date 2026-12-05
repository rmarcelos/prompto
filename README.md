# Prompto

Aplicação Rails 8 com Propshaft, Turbo, Vue 3 via CDN, PostgreSQL e ActiveStorage.

## Requisitos

- Ruby conforme [.ruby-version](.ruby-version)
- PostgreSQL 17+
- libvips
- Docker e docker-compose para execução containerizada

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

## Docker

O ambiente de desenvolvimento sobe web e PostgreSQL:

```sh
docker-compose up --build
```

O serviço web executa `bin/rails db:prepare` antes de iniciar o servidor em `http://localhost:3000`.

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
