# frozen_string_literal: true

# route_name => [page_id, url_slug] — source de vérité unique pour les pages publiques
PUBLIC_PAGES = {
  about:                     %w[about about],
  association:               %w[association association],
  adhesion:                  %w[become_member adhesion],
  actualites:                %w[news actualites],
  contact:                   %w[contact_us contact],
  faq:                       %w[faq faq],
  galerie:                   %w[gallery galerie],
  mentions_legales:          %w[terms mentions-legales],
  confidentialite:           %w[privacy_policy confidentialite],
  newsletter_desinscription: %w[newsletter_unsubscribe_success newsletter/desinscription-confirmee]
}.freeze

PAGE_ID_TO_ROUTE = PUBLIC_PAGES.each_with_object({}) { |(name, (pid, _)), h| h[pid] = name }.freeze

Rails.application.routes.draw do
  namespace :admin do
    root to: "dashboard#index"
    resources :blogs
    resources :gallery_photos, only: %i[index create update destroy] do
      collection { patch :reorder }
      member { get :original }
    end
    resources :gallery_albums, only: %i[new create edit update destroy]
    get "gallery_albums", to: redirect("/admin/gallery_photos") # no list page: albums are listed in the gallery
    resources :dashboard, only: %i[index], path: "dashboard"
    resource :recent_activity, only: :show
    resources :imports, only: %i[index create]
    resources :import_runs, only: :show
    resources :import_rows, only: :update do
      resource :correction, only: %i[edit update], module: :import_rows
    end
    namespace :hubs do
      get :memberships
      get :pages
    end
    resource :opening_hours, only: %i[show edit update]
    resource :exceptional_closure, only: %i[update] do
      resource :announcement, module: :exceptional_closures, only: :create
    end
    resources :bug_reports, only: %i[index update] do
      patch :close_not_found, on: :collection
    end
    resources :contact_messages, only: %i[index show] do
      patch :handle, on: :member
    end
    resources :room_bookings, except: %i[destroy] do
      get :planning, on: :collection
      post :notify_requester, on: :member
    end
    resources :feature_flags, only: %i[index update], param: :key
    resources :journal_entries, only: :index, path: "journal"
    # Un don s'enregistre à l'accueil ; anciennes adresses gardées pour les favoris.
    %w[donations donations/new].each do |former_path|
      get former_path, to: redirect { |_path_params, request|
        "/admin/front_desk?#{request.query_parameters.slice("person_id").merge("donation" => "1").to_query}"
      }
    end
    get "members/:id/edit_person", to: redirect("/admin/members/%{id}/profile/edit") # former URL (bookmarks)
    get "members/:id/edit", to: redirect("/admin/members/%{id}/profile/edit")
    resources :members, controller: "members", except: %i[edit update] do
      post :restore, on: :member
      post :invite_account, on: :member
      resource :profile, module: :members, only: %i[edit update]
      resource :account, module: :members, only: %i[edit update]
      resources :attendances, module: :members, only: :create
      get "attendances/new", to: redirect("/admin/front_desk?person_id=%{member_id}")
      resource :role, module: :members, only: %i[update]
      # Les ventes se font à l'accueil ; anciennes adresses gardées pour les favoris.
      get "membership", to: redirect("/admin/members/%{member_id}#membership")
      get "membership/new", to: redirect("/admin/front_desk?person_id=%{member_id}")
      resource :membership, only: %i[update destroy]
    end
    resources :roles, only: %i[index]
    # Passage au comptoir (docs/domain/happy_path_flows.md §8) : accueil habituel, ou accueil d'un événement.
    concern :front_desk do
      resource :front_desk, only: :show do
        scope module: :front_desk do
          resources :people, only: %i[index show new create]
          resource :checkout, only: :create
        end
      end
    end
    concerns :front_desk
    resources :events, only: %i[new create edit update destroy index], concerns: :front_desk
    resource :session, only: %i[new create destroy]
    resource :notepad, only: %i[edit update]
    resources :faqs, only: %i[index new create edit update destroy] do
      collection { patch :reorder }
    end
    resources :board_members, only: %i[index new create edit update destroy] do
      collection { patch :reorder }
    end
    resources :milestones, only: %i[index new create edit update destroy]
    resources :partners, only: %i[index new create edit update destroy] do
      collection { patch :reorder }
    end
    resources :attendance_lists do
      resources :attendances, only: %i[new index create destroy]
    end
    resources :payments, only: %i[show edit update index destroy] do
      post :restore, on: :member
      resource :donation_receipt, only: %i[show create], controller: "donation_receipts" do
        post :resend
      end
    end
    resources :health_reports, only: %i[index]
    resource :audience, only: %i[show]
    resource :sumup_trial, only: %i[show] # trial, issue #859
    resources :attendances, only: %i[index new create destroy]
    get "memberships", to: redirect("/admin/members")
    resources :memberships, only: [] do
      resource :payment, module: :memberships, only: %i[new create]
    end
    resources :membership_categories, only: %i[new create edit update destroy]
    resources :rates, only: %i[new create edit update destroy]
    resources :group_offers, only: %i[show new create edit update destroy] do
      post :change_price, on: :member
      post :archive, on: :member
      post :unarchive, on: :member
    end
    resources :membership_types, only: %i[index show new create edit update destroy] do
      post :change_price, on: :member
      post :archive, on: :member
      post :unarchive, on: :member
    end
    resources :contribution_formulas, only: %i[index show new create edit update destroy] do
      post :change_price, on: :member
      post :archive, on: :member
      post :unarchive, on: :member
    end
    get "contributions/new", to: redirect { |_path_params, request| "/admin/front_desk?#{request.query_parameters.slice("person_id").to_query}" }
    resources :member_numbers, only: [] do
      post :suggest, on: :collection
      patch :change, on: :member
    end
    resources :duplicates, only: %i[index] do
      post :merge, on: :collection
    end
    resources :exports, only: %i[index show] do
      get :newsletter_subscribed, on: :collection
      get :all_users, on: :collection
    end
  end

  resources :events, only: %i[show index] do
    get :upcoming, on: :collection
    get :past, on: :collection
  end

  resources :gallery_albums, only: :show, path: "galerie", param: :slug

  # Pages publiques — générées depuis PUBLIC_PAGES (une seule source de vérité)
  PUBLIC_PAGES.each do |route_name, (page_id, slug)|
    get "/#{slug}", to: "pages#show", defaults: { id: page_id }, as: route_name
  end

  # page_path('become_member') => '/adhesion'
  # page_path('news', anchor: 'evenements') => '/actualites#evenements'
  direct(:page) do |id, options|
    route_name = PAGE_ID_TO_ROUTE[id.to_s] || :root
    send(:"#{route_name}_path", **options)
  end

  # Redirects permanents /pages/:id → URL propre (bookmarks, SEO, liens emails)
  get "/pages/:id", to: redirect(status: 301) { |params, _|
    route_name = PAGE_ID_TO_ROUTE[params[:id]]
    if route_name
      "/#{PUBLIC_PAGES[route_name][1]}"
    else
      { "blog_newsletter"      => "/",
        "circus_details"       => "/association#le-cirque",
        "graphic_arts_details" => "/association#les-arts-graphiques" }.fetch(params[:id], "/")
    end
  }

  resources :bug_reports, only: %i[create]
  resource :session, only: %i[new create destroy]
  resources :passwords, only: %i[new create edit update], param: :token do
    get :request_reset, on: :collection
  end
  resource :registration, only: %i[new create]
  # Première connexion : demander le lien (new/create), puis choisir son mot de passe (edit/update).
  resources :account_activations, only: %i[new create edit update], param: :token
  resource :consent, only: %i[edit update]
  # « Continuer avec Google » (docs/domain/happy_path_flows.md §10). POST /auth/google_oauth2 is
  # answered by the OmniAuth middleware (config/initializers/omniauth.rb), which sends to Google.
  get "auth/google_oauth2/callback", to: "omniauth_callbacks#create", as: :google_callback
  resource :google_account, only: %i[new create destroy], path: "auth/google/confirmation"
  # Signed in: link Google (offer after a password sign-in) or remove it (settings).
  resource :google_link, only: :destroy, path: "settings/google" do
    get :offer
    post :accept
    delete :decline
  end
  # Notifications of the device in use (docs/development/push_notifications.md).
  resource :push_subscription, only: %i[create destroy], path: "settings/notifications" do
    post :test
  end
  resource :welcome_banner, only: :destroy
  resources :event_interests, only: %i[create destroy]
  resources :blogs, only: %i[show] do
    get :latest, on: :collection
    get :index, on: :collection, as: :newsletter
  end
  resources :partners, only: %i[index]
  # The member's own account, never someone else's: no id in the address.
  resource :user, only: %i[show update destroy], path: "mon-compte"
  get "/users/:id", to: redirect("/mon-compte", status: 301)

  # Route for newsletter signup from footer
  post "/newsletter_signup", to: "users#newsletter_signup", as: "newsletter_signup"

  get "/newsletter/confirm/:token", to: "users#confirm_newsletter", as: "newsletter_confirm"

  # Route for newsletter unsubscribe by token (from emails)
  get "/newsletter/unsubscribe/:token", to: "users#unsubscribe_by_token", as: "newsletter_unsubscribe"

  root "home#index"
  # Pages de démonstration (polices, terrain de jeu graffiti) : développement uniquement.
  if Rails.env.development?
    get "fonts", to: "home#font_examples", as: "font_examples"
    get "/white-page", to: "pages#show", defaults: { id: "white_page" }, as: :white_page
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
  get "sitemap.xml", to: "sitemaps#show", defaults: { format: :xml }, as: :sitemap

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # Format forcé : sans lui, une requête « Accept: text/html » (bots, crawlers) cherche
  # pwa/service-worker.html et finit en 500.
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker, defaults: { format: :js }

  # Defines the root path route ("/")
  # root "posts#index"

  # Route pour le formulaire de contact
  post "/submit_contact", to: "contacts#create"

  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  resource :settings, only: %i[show update], controller: "settings"

  # Doit rester la toute dernière route : capture tout ce qui ne matche rien au-dessus,
  # pour faire remonter les 404 de routage dans le reporting automatique de bugs (sinon
  # servi directement par Rails via public/404.html, sans jamais passer par un contrôleur).
  # Les routes des moteurs Rails (/rails/active_storage, /rails/action_mailbox...) sont tracées
  # après celles de l'app : sans cette exclusion, chaque image Active Storage tombe en 404.
  match "*unmatched", to: "application#url_not_found", via: :all,
        constraints: ->(request) { !request.path.start_with?("/rails/") }
end
