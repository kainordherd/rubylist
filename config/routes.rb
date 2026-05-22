Rails.application.routes.draw do
  root "groups#index"

  get "login", to: "sessions#new"
  post "login", to: "sessions#create"
  get "login/magic/:token", to: "sessions#magic", as: :magic_login
  post "login/code", to: "sessions#verify_code", as: :verify_login_code
  delete "logout", to: "sessions#destroy"

  resources :groups, only: %i[index show] do
    get "search", to: "search#index", as: :search
    get "archives/:year", to: "archives#year", as: :archive_year
    get "archives/:year/:month", to: "archives#month", as: :archive_month
    get "post", to: "posts#new", as: :new_post
    post "post", to: "posts#create", as: :post
    get "messages/:message_id/reply", to: "replies#new", as: :new_message_reply
    post "messages/:message_id/reply", to: "replies#create", as: :message_replies
    resource :membership, only: %i[create destroy]
    resources :threads, only: :show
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
    post :postmark, to: "postmark#create"
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
end
