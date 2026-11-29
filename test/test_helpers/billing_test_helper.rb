# Switches billing on and off by setting the Stripe env vars for one test.
# Every test starts with billing off (none of the vars set) and the vars are
# restored afterwards. Keys are random and built at runtime, so no key-like
# literal appears in the test suite, and nothing ever calls Stripe:
# subscriptions come from Pay's fake processor.
module BillingTestHelper
  BILLING_ENV = [
    Billing::PUBLIC_KEY_ENV, Billing::SECRET_KEY_ENV, "STRIPE_PRICE_PRO_MONTHLY", "STRIPE_PRICE_PRO_YEARLY"
  ].freeze

  def self.included(base)
    base.setup do
      @stashed_billing_env = BILLING_ENV.to_h { |key| [ key, ENV[key] ] }
      BILLING_ENV.each { |key| ENV.delete(key) }
    end
    base.teardown do
      @stashed_billing_env&.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
    end
  end

  def stripe_key(kind, mode)
    [ kind, mode, SecureRandom.alphanumeric(24) ].join("_")
  end

  # Test-mode keys, plus price ids for the paid plans (pass prices: [] to
  # leave them unset).
  def enable_billing(prices: %w[ STRIPE_PRICE_PRO_MONTHLY STRIPE_PRICE_PRO_YEARLY ])
    ENV[Billing::PUBLIC_KEY_ENV] = stripe_key("pk", "test")
    ENV[Billing::SECRET_KEY_ENV] = stripe_key("sk", "test")
    prices.each { |key| ENV[key] = "price_#{SecureRandom.alphanumeric(14)}" }
  end

  def use_live_stripe_keys
    ENV[Billing::PUBLIC_KEY_ENV] = stripe_key("pk", "live")
    ENV[Billing::SECRET_KEY_ENV] = stripe_key("sk", "live")
  end

  # Subscribes +account+ to +plan_id+ through Pay's fake processor.
  def subscribe_with_fake_processor(account, plan_id, **options)
    price = Plan.find(plan_id).price_id || raise(ArgumentError, "#{plan_id} has no price id set")
    account.set_payment_processor(:fake_processor, allow_fake: true)
    account.payment_processor.subscribe(plan: price, **options)
  end
end
