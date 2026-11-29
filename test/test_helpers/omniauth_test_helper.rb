# Drives GitHub/Google sign-in through OmniAuth's test mode: no network,
# the provider's answer comes from OmniAuth.config.mock_auth.
module OmniauthTestHelper
  PROVIDER_ENV = OauthProviders::PROVIDERS.values.flat_map { |config| config[:env] }.freeze

  def self.included(base)
    base.setup { stash_provider_env }
    base.teardown do
      restore_provider_env
      OauthProviders::ALL.each { |provider| OmniAuth.config.mock_auth.delete(provider.to_sym) }
    end
  end

  # Enables the given providers for this test (random credentials).
  def enable_oauth_providers(*providers)
    providers = OauthProviders::ALL if providers.empty?
    providers.each do |provider|
      OauthProviders::PROVIDERS.fetch(provider.to_s)[:env].each { |key| ENV[key] = SecureRandom.hex(8) }
    end
  end

  def disable_oauth_providers
    PROVIDER_ENV.each { |key| ENV.delete(key) }
  end

  # What the provider says about the person signing in.
  def mock_oauth(provider, uid:, email:, verified: true)
    provider = provider.to_s
    extra =
      if provider == "github"
        { "all_emails" => [ { "email" => email, "primary" => true, "verified" => verified } ] }
      else
        { "raw_info" => { "email" => email, "email_verified" => verified } }
      end

    OmniAuth.config.mock_auth[provider.to_sym] = OmniAuth::AuthHash.new(
      provider: provider, uid: uid.to_s, info: { "email" => email }, extra: extra
    )
  end

  # Clicks "Continue with <provider>" (POST) and follows the provider back
  # to the callback.
  def oauth_sign_in(provider, origin: nil)
    post "/auth/#{provider}", params: (origin ? { origin: origin } : {})
    assert_response :redirect
    follow_redirect!
  end

  private
    def stash_provider_env
      @stashed_provider_env = PROVIDER_ENV.to_h { |key| [ key, ENV[key] ] }
      disable_oauth_providers
    end

    def restore_provider_env
      @stashed_provider_env&.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
    end
end
