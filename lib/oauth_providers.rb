# The OAuth providers people can sign in with. A provider is enabled only
# when both of its env vars are set, so the app runs fine with no keys:
# no buttons are shown and its /auth routes return 404.
module OauthProviders
  PROVIDERS = {
    "github" => { name: "GitHub", env: %w[ GITHUB_CLIENT_ID GITHUB_CLIENT_SECRET ] },
    "google_oauth2" => { name: "Google", env: %w[ GOOGLE_CLIENT_ID GOOGLE_CLIENT_SECRET ] }
  }.freeze
  ALL = PROVIDERS.keys.freeze

  # Matches the OmniAuth request and callback paths.
  PATH = %r{\A/auth/(?<provider>[^/]+)(?:/callback)?/?\z}

  module_function

  def enabled
    ALL.select { |provider| enabled?(provider) }
  end

  def enabled?(provider)
    config = PROVIDERS[provider.to_s]
    config.present? && config[:env].all? { |key| ENV[key].present? }
  end

  def name_for(provider)
    PROVIDERS.dig(provider.to_s, :name) || provider.to_s.titleize
  end

  def client_id(provider)
    ENV[PROVIDERS.fetch(provider.to_s)[:env].first]
  end

  def client_secret(provider)
    ENV[PROVIDERS.fetch(provider.to_s)[:env].last]
  end

  # The email the provider says it has verified, or nil.
  def verified_email(auth)
    case auth.provider.to_s
    when "github"
      emails = Array(auth.dig("extra", "all_emails"))
      verified = emails.select { |e| e["verified"] }
      (verified.find { |e| e["primary"] } || verified.first)&.dig("email")
    when "google_oauth2"
      verified = auth.dig("extra", "raw_info", "email_verified")
      auth.dig("info", "email") if verified == true || verified.to_s == "true"
    end.presence
  end

  # Rack middleware placed in front of OmniAuth: /auth/<provider> and its
  # callback 404 unless the provider is enabled.
  class Gate
    def initialize(app)
      @app = app
    end

    def call(env)
      match = PATH.match(env["PATH_INFO"].to_s)
      if match && match[:provider] != "failure" && !OauthProviders.enabled?(match[:provider])
        [ 404, { "content-type" => "text/plain" }, [ "Not Found" ] ]
      else
        @app.call(env)
      end
    end
  end
end
