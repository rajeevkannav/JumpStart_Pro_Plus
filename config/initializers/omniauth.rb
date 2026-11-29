require Rails.root.join("lib/oauth_providers").to_s

# Sign in with GitHub or Google. Both strategies are always mounted, but
# OauthProviders::Gate answers 404 for a provider whose env vars aren't set,
# and the credentials are read from ENV on every request (setup phase), so
# the app boots and works with no keys at all.
#
# The request phase is POST-only (OmniAuth 2 default) and
# omniauth-rails_csrf_protection checks the Rails authenticity token.
Rails.application.config.middleware.use OauthProviders::Gate

Rails.application.config.middleware.use OmniAuth::Builder do
  credentials = lambda do |env|
    strategy = env["omniauth.strategy"]
    provider = strategy.name.to_s
    strategy.options.client_id = OauthProviders.client_id(provider)
    strategy.options.client_secret = OauthProviders.client_secret(provider)
  end

  provider :github, nil, nil, scope: "user:email", setup: credentials
  provider :google_oauth2, nil, nil, scope: "email,profile", prompt: "select_account", setup: credentials
end

OmniAuth.config.allowed_request_methods = %i[ post ]
OmniAuth.config.logger = Rails.logger
# Send every failure (denied consent, bad state, CSRF) to /auth/failure,
# in development too, instead of raising.
OmniAuth.config.on_failure = ->(env) { OmniAuth::FailureEndpoint.new(env).redirect_to_failure }
