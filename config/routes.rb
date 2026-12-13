Rails.application.routes.draw do
  root 'users#home'

  devise_for :users, path: '', path_names: {
    sign_in: 'login',
    sign_out: 'logout'
  }

  # member routes → adding a extra action to a resource: users/12/avatar
  resources :users do
    member do
      patch :avatar
      delete :avatar, action: :destroy_avatar
      patch :team_memberships
    end
  end

  # nested resources → each team_users belongs to a team: teams/3/team_users/12
  resources :teams do
    resources :team_users, only: [:create, :update, :destroy], param: :user_id
    # T36 (D2): a própria pessoa entra (POST, sempre como membro) e sai (DELETE) do time pela página dele.
    resource :membership, only: %i[create destroy], controller: "team_memberships"
  end

  # A Ajuda (/help) não passa pelas rotas: é o site estático de docs/, copiado para public/help na
  # imagem de produção e servido pelo ActionDispatch::Static.

  # Categorias e etiquetas (D3): qualquer logado cria pelo editor, no combobox (T30) e no modal de etiquetas (T31).
  # Admin e moderador listam, criam, renomeiam e excluem na página "Categorias e etiquetas" (T32); excluir com um
  # destino mescla.
  resources :categories, only: %i[index create update destroy]
  resources :tags, only: %i[index create update destroy]

  resources :prompts do
    resource :favorite, only: [:create, :destroy]
    # Copiar o texto registra o uso (T33): no máximo 1 por pessoa por prompt por dia. Só JSON, chamado pelo JS de copiar.
    resource :usage, only: :create, defaults: { format: :json }
    resources :prompt_teams, only: [:destroy], param: :team_id
    # Comentários (T34): cada pessoa cria, edita e exclui o seu (moderador e admin excluem qualquer um; a exclusão é
    # lógica). O autor do prompt fixa um comentário (D4): PATCH /pin fixa, DELETE /pin solta.
    resources :comments, only: %i[create update destroy] do
      member do
        patch :pin
        delete :pin, action: :unpin
      end
      resource :vote, controller: 'comment_votes', only: [:create, :destroy]
    end
  end

  get 'home', to: 'users#home', as: :home
end
