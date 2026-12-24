Rails.application.routes.draw do
  devise_for :users, controllers: {
    registrations: "users/registrations"
  }

  # ログイン後の初期設定
  namespace :onboarding do
    resource :nickname, only: [ :edit, :update ]
    resource :personality_type, only: [ :edit, :update ]
    resource :companion, only: [ :edit, :update ]
  end

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # サイトの入口「/」にアクセスしたら、TOPページを表示する
  root "pages#home"
  get "companions", to: "pages#companions", as: :companions
  patch "home/guide", to: "homes#complete_guide", as: :home_guide

  # ログイン後のホーム
  get "home", to: "homes#show", as: :home

  resources :records, only: [ :index, :show, :destroy ] do
    get :favorites, on: :collection

    resource :favorite, only: [ :create, :destroy ],
                        controller: "record_favorites"
  end

  resource :settings, only: [ :show, :update ]

  namespace :settings do
    resource :email, only: [ :edit, :update ]
    resource :companion, only: [ :edit, :update ]
    resource :password, only: [ :edit, :update ]
    resource :withdrawal, only: [ :show ]
  end

  resources :reflections, only: [ :new, :create, :show ] do
    resources :messages, only: [ :create ], controller: "reflection_messages"
    resource :retry, only: [ :create ], controller: "reflection_retries"
    resource :summary, only: [ :show, :create, :update ], controller: "reflection_summaries"
  end

  # 未ログインでも閲覧できる利用規約・プライバシーポリシー
  get "terms", to: "pages#terms"
  get "privacy", to: "pages#privacy"

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"
end
