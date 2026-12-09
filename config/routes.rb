Rails.application.routes.draw do
  devise_for :users, controllers: { registrations: "users/registrations" }
  root to: "pages#home"

  get "up" => "rails/health#show", as: :rails_health_check
  # Installable app ("Add to home screen"): name, icons and colours (app/views/pwa/manifest.json.erb)
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest

  resources :events, only: [:show, :new, :create, :edit, :update, :destroy] do
    member do
      patch :launch_vote  # organizer opens the vote with a deadline
      patch :submit_votes # a member locks their votes
    end
    resources :invitations, only: [:create] do
      collection { get :suggestions } # name autocomplete for the organizer
    end
    resource  :preference,  only: [:edit, :update, :destroy]
    resources :suggestions, only: [:index, :create]
    resource  :result,      only: [:show]
  end

  # Pop-ups for the steps of a trip: marked read once shown
  resources :notifications, only: [] do
    member { patch :read }
  end

  # Destination autocomplete on the trip form (Google Places)
  get "destinations" => "destinations#index", as: :destinations

  # Shareable invite link: /join/<event.invitation_link>
  get "join/:token", to: "invitations#join", as: :join

  resources :invitations, only: [:update, :destroy] do
    member { patch :remind }
  end
  resources :suggestions, only:[] do
    resources :votes, only: [:create]
    end
  resource :profile, only: [:show, :update] # /profile, the current user's own
  resource :avatar, only: [:show, :update], path: "account/avatar" # /account/avatar, picture picker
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
