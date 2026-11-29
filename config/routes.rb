Rails.application.routes.draw do
  resource :session
  # Second step of sign-in for users with two-factor on.
  get "session/two_factor", to: "sessions/two_factors#new", as: :new_session_two_factor
  post "session/two_factor", to: "sessions/two_factors#create", as: :session_two_factor
  resource :sudo, only: [ :new, :create ]
  # Sign in with GitHub/Google. POST /auth/:provider (the request phase) is
  # handled by the OmniAuth middleware; disabled providers 404.
  get "auth/failure", to: "omniauth_callbacks#failure", as: :omniauth_failure
  get "auth/:provider/callback", to: "omniauth_callbacks#create", as: :omniauth_callback,
    constraints: { provider: Regexp.union(%w[ github google_oauth2 ]) }
  resources :passwords, param: :token
  resource :registration, only: [ :new, :create ]
  resource :email_confirmation, only: [ :show, :create ]
  resources :accounts do
    resource :switch, only: :create, module: :accounts
    # Plan and subscription of an account (owner only; 404 while billing is off).
    resource :billing, only: :show, module: :accounts do
      # PDF receipts of the account's successful charges (owner only).
      resources :receipts, only: :show, format: true, constraints: { format: "pdf" }
    end
    # Stripe Embedded Checkout for a paid plan (owner only, sudo; 404 while
    # billing is off). show is the page Stripe returns to.
    resource :checkout, only: %i[ new show ], module: :accounts
    # One-time "Support pack" purchase with Embedded Checkout (owner only,
    # sudo; 404 while billing is off or STRIPE_PRICE_SUPPORT_PACK is unset).
    resource :support_pack, only: %i[ new show ], module: :accounts
    # Stripe's hosted billing portal (owner only, sudo; 404 while billing is off).
    resource :billing_portal, only: :create, module: :accounts
  end
  get "account", to: "accounts#show", as: :current_account
  # Older form-posted switch (account_id in the body); same controller.
  post "account/switch", to: "accounts/switches#create", as: :account_selection
  # Invitations to Current.account (admins and owners of team accounts).
  scope "account", module: :accounts, as: :account do
    resources :invitations, only: %i[ index new create destroy ]
    # Members of Current.account (everyone lists; admins and owners remove;
    # members leave; owners change roles).
    resources :members, only: %i[ index destroy ] do
      resource :role, only: :update
    end
    # Owner hands Current.account to another member (sudo required).
    resource :ownership_transfer, only: %i[ new create ]
  end
  get "invitations/:token", to: "invitation_acceptances#show", as: :invitation_acceptance
  namespace :settings do
    resources :sessions, only: [ :index, :destroy ] do
      delete :others, on: :collection, action: :destroy_others
    end
    get "account/delete", to: "account_deletions#new", as: :new_account_deletion
    post "account/delete", to: "account_deletions#create", as: :account_deletion
    # TOTP two-factor for Current.user (sudo required to change it).
    resource :two_factor, only: %i[ show new create destroy ]
    # GitHub/Google identities of Current.user (sudo required to disconnect).
    resources :connected_accounts, only: %i[ index destroy ]
    # Current.user's email switches per kind of notification.
    resource :notifications, only: %i[ show update ]
    # Current.user's personal API tokens (sudo to create or revoke; revoking
    # keeps the row). Plain tokens are shown once, on create.
    resources :api_tokens, only: %i[ index new create destroy ]
  end
  # App-wide dashboard for staff only (everyone else gets a 404).
  get "staff", to: "staff/dashboard#show", as: :staff_dashboard
  # Staff write the app-wide "What's New" feed (everyone else gets a 404).
  namespace :staff do
    resources :announcements, only: %i[ index new create edit update destroy ]
    # Read-only user directory and the append-only staff audit log.
    resources :users, only: %i[ index show ] do
      # Start acting as this user (staff, sudo; not yourself, staff or deleted users).
      resource :impersonation, only: :create
    end
    get "audit", to: "audit_events#index", as: :audit_events
    # Read-only configuration checks (names and on/off only; no form).
    resource :configuration, only: :show, path: "config"
  end
  # Mission Control Jobs (Solid Queue dashboard). Its controllers inherit from
  # Staff::JobsBaseController, so everyone but staff gets a 404.
  mount MissionControl::Jobs::Engine, at: "/staff/jobs", as: :staff_jobs
  # Stop impersonating (only inside an impersonated session; otherwise 404).
  resource :impersonation, only: :destroy
  # Published announcements for signed-in users; visiting marks them read.
  get "whats_new", to: "whats_new#show", as: :whats_new
  # The signed-in user's own in-app notifications (others' are a 404).
  resources :notifications, only: %i[ index update ] do
    patch :mark_all_read, on: :collection
  end
  # Stripe webhooks (signed with STRIPE_WEBHOOK_SECRET; 404 while billing is
  # off or no secret is set). Pay's path; Pay's engine itself isn't mounted.
  post "pay/webhooks/stripe", to: "stripe_webhooks#create", as: :stripe_webhook
  # JSON API v1 (Bearer personal API tokens; see Api::V1::BaseController).
  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      get "me", to: "me#show", as: :me
      # Sign in with email + password (+ OTP) for a token; sign out revokes it.
      post "auth", to: "auth#create", as: :auth
      delete "auth", to: "auth#destroy"
      resources :accounts, only: %i[ index show ]
      match "*path", to: "base#not_found", via: :all, as: :not_found
    end
  end
  # Public API reference (static; every /api/v1 route must appear on it).
  get "docs/api", to: "docs#api", as: :api_docs
  # Hotwire Native path configuration (public; ios_v1 and android_v1).
  get "configurations/:platform", to: "configurations#show", as: :hotwire_native_configuration,
    format: true, constraints: { platform: /(ios|android)_v1/, format: "json" }
  # Public pages only (see Sitemap); robots.txt points here.
  get "sitemap.xml", to: "sitemaps#show", as: :sitemap, defaults: { format: :xml }, format: false
  # Crawl rules with an absolute Sitemap URL (public/robots.txt can't know the host).
  get "robots.txt", to: "robots#show", as: :robots, format: false
  get "up" =>"rails/health#show", as: :rails_health_check
  root "pages#home"
end
