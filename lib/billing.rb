# Whether billing (Stripe, through the Pay gem) is switched on.
#
# Stripe runs in test mode only: billing is enabled only when
# STRIPE_PUBLIC_KEY starts with "pk_test_" and STRIPE_SECRET_KEY starts with
# "sk_test_". Live keys, a mix of live and test keys, or no keys at all leave
# billing off, so the app works with no Stripe account. While billing is off
# no billing links are shown and every billing route answers 404.
#
# The keys are read from ENV on every call (never cached), so a deploy that
# adds or removes them takes effect on the next boot of each process and
# tests can switch billing on and off.
module Billing
  PUBLIC_KEY_ENV = "STRIPE_PUBLIC_KEY".freeze
  SECRET_KEY_ENV = "STRIPE_SECRET_KEY".freeze
  # Signing secret (whsec_...) of the test-mode webhook endpoint in Stripe.
  WEBHOOK_SECRET_ENV = "STRIPE_WEBHOOK_SECRET".freeze
  TEST_PUBLIC_PREFIX = "pk_test_".freeze
  TEST_SECRET_PREFIX = "sk_test_".freeze
  LIVE_PREFIXES = %w[ pk_live_ sk_live_ rk_live_ ].freeze
  # Stripe.js, the only third-party script the app loads (checkout page).
  STRIPE_JS_ORIGIN = "https://js.stripe.com".freeze
  STRIPE_JS_URL = "#{STRIPE_JS_ORIGIN}/v3/".freeze
  # Frames and API hosts Stripe's Embedded Checkout needs (checkout page only).
  STRIPE_FRAME_SOURCES = %w[ https://js.stripe.com https://*.js.stripe.com https://checkout.stripe.com https://hooks.stripe.com ].freeze
  STRIPE_CONNECT_SOURCES = %w[ https://api.stripe.com https://checkout.stripe.com https://merchant-ui-api.stripe.com ].freeze

  # The checkout gateway (StripeCheckout) and billing portal gateway
  # (StripeBillingPortal) by default. Tests assign fakes.
  class << self
    attr_writer :checkout, :portal

    def checkout
      @checkout ||= StripeCheckout.new
    end

    def portal
      @portal ||= StripeBillingPortal.new
    end
  end

  module_function

  def enabled?
    public_key.to_s.start_with?(TEST_PUBLIC_PREFIX) && secret_key.to_s.start_with?(TEST_SECRET_PREFIX)
  end

  # True when either key is a live-mode key (billing then stays off).
  def live_keys?
    [ public_key, secret_key ].compact.any? { |key| key.start_with?(*LIVE_PREFIXES) }
  end

  # The webhook endpoint answers only while billing is on and a signing
  # secret is set (otherwise 404).
  def webhooks_enabled?
    enabled? && webhook_secret.present?
  end

  def webhook_secret
    ENV[WEBHOOK_SECRET_ENV].presence
  end

  def public_key
    ENV[PUBLIC_KEY_ENV].presence
  end

  def secret_key
    ENV[SECRET_KEY_ENV].presence
  end

  # True for an https URL on stripe.com or one of its subdomains (billing
  # portal sessions, hosted invoices). Anything else is never linked to or
  # redirected to.
  def stripe_url?(url)
    uri = URI.parse(url.to_s)
    host = uri.host.to_s.downcase
    uri.is_a?(URI::HTTPS) && uri.userinfo.nil? && (host == "stripe.com" || host.end_with?(".stripe.com"))
  rescue URI::InvalidURIError
    false
  end

  # Logs one line when live keys are configured, so the reason billing is
  # off is visible. Never logs the keys themselves.
  def warn_about_live_keys(logger = Rails.logger)
    return false unless live_keys?

    logger&.warn("[Billing] Live Stripe keys found; billing stays disabled (test-mode keys only).")
    true
  end
end
