Rails.application.routes.draw do
  root "groups#index"

  get "login", to: "sessions#new"
  post "login", to: "sessions#create"
  get "login/magic/:token", to: "sessions#magic", as: :magic_login
  post "login/code", to: "sessions#verify_code", as: :verify_login_code
  delete "logout", to: "sessions#destroy"

  resources :groups, only: %i[index show] do
    resource :membership, only: %i[create destroy]
    resources :messages, only: :show do
      resources :attachments, only: :show
    end
  end

  get "unsubscribe/:token", to: "unsubscribes#show", as: :unsubscribe
  post "unsubscribe/:token", to: "unsubscribes#create"

  namespace :admin do
    resources :groups do
      resources :memberships, only: %i[create update destroy] do
        member do
          patch :suspend
          patch :reactivate
        end
      end
    end
    resources :moderation, only: %i[index update]
    resources :audit_logs, only: :index
    resources :operation_logs, only: :index
    resources :suppressions, only: %i[index create] do
      member do
        patch :resolve
      end
    end
    resource :system, only: :show, controller: :system
    post "maintenance/cleanup_auth_challenges", to: "maintenance#cleanup_auth_challenges", as: :maintenance_cleanup_auth_challenges
    post "maintenance/cleanup_webhook_events", to: "maintenance#cleanup_webhook_events", as: :maintenance_cleanup_webhook_events
    post "maintenance/recover_delivery_queue", to: "maintenance#recover_delivery_queue", as: :maintenance_recover_delivery_queue
    post "maintenance/replay_webhook_events", to: "maintenance#replay_webhook_events", as: :maintenance_replay_webhook_events
    resources :deliveries, only: :index do
      member do
        patch :retry
      end
    end
    resources :webhook_events, only: :index do
      member do
        patch :replay
      end
    end
  end

  namespace :webhooks do
    namespace :postmark do
      post :inbound
      post :bounce
      post :complaint
      post :suppression
      post :delivery
    end
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
end
