Rails.application.routes.draw do
  devise_for :users
  root to: "pages#home"

  get "up" => "rails/health#show", as: :rails_health_check

  resources :events, only: [:index, :show, :new, :create, :destroy] do
    resources :invitations, only: [:create]
    resource  :preference,  only: [:edit, :update]
    resources :suggestions, only: [:index, :create]
    resource  :result,      only: [:show]
  end

  resources :invitations, only: [:update] do
    member { patch :remind }
  end
  resources :suggestions, only:[] do
    resources :votes, only: [:create]
    end
  resources :profiles, only: [:update]
end

# POST	users	create
# PATCH	profiles	update
# GET	events	new
# POST	events	create
# POST	invitations	create
# GET	preferences	edit
# PATCH	preferences	update
# GET	suggestions	index
# POST	votes	create
# GET	results	show
