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
  TEST_PUBLIC_PREFIX = "pk_test_".freeze
  TEST_SECRET_PREFIX = "sk_test_".freeze
  LIVE_PREFIXES = %w[ pk_live_ sk_live_ rk_live_ ].freeze

  module_function

  def enabled?
    public_key.to_s.start_with?(TEST_PUBLIC_PREFIX) && secret_key.to_s.start_with?(TEST_SECRET_PREFIX)
  end

  # True when either key is a live-mode key (billing then stays off).
  def live_keys?
    [ public_key, secret_key ].compact.any? { |key| key.start_with?(*LIVE_PREFIXES) }
  end

  def public_key
    ENV[PUBLIC_KEY_ENV].presence
  end

  def secret_key
    ENV[SECRET_KEY_ENV].presence
  end

  # Logs one line when live keys are configured, so the reason billing is
  # off is visible. Never logs the keys themselves.
  def warn_about_live_keys(logger = Rails.logger)
    return false unless live_keys?

    logger&.warn("[Billing] Live Stripe keys found; billing stays disabled (test-mode keys only).")
    true
  end
end
