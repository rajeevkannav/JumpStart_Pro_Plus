# Switches billing on and off by setting the Stripe env vars for one test.
# Every test starts with billing off (none of the vars set) and the vars are
# restored afterwards. Keys are random and built at runtime, so no key-like
# literal appears in the test suite, and nothing ever calls Stripe:
# subscriptions come from Pay's fake processor.
module BillingTestHelper
  BILLING_ENV = [
    Billing::PUBLIC_KEY_ENV, Billing::SECRET_KEY_ENV, "STRIPE_PRICE_PRO_MONTHLY", "STRIPE_PRICE_PRO_YEARLY"
  ].freeze

  # Stands in for StripeCheckout in tests. #start records a pending session
  # for the account and plan; #complete (the return page) subscribes that
  # same account through Pay's fake processor. Nothing reaches Stripe.
  class FakeCheckout
    attr_reader :started

    def initialize
      @sessions = {}
      @started = []
    end

    def start(account:, plan:, return_url:)
      id = "cs_test_#{SecureRandom.alphanumeric(24)}"
      @sessions[id] = { account_id: account.id, price_id: plan.price_id }
      @started << { account: account, plan: plan, return_url: return_url, session_id: id }
      StripeCheckout::Session.new(id: id, client_secret: [ id, "secret", SecureRandom.alphanumeric(16) ].join("_"))
    end

    def complete(account:, session_id:)
      session = @sessions[session_id]
      return unless session && session[:account_id] == account.id

      @sessions.delete(session_id)
      account.set_payment_processor(:fake_processor, allow_fake: true)
      account.payment_processor.subscribe(plan: session[:price_id])
    end

    def last_session_id
      started.last&.fetch(:session_id)
    end
  end

  def self.included(base)
    base.setup do
      @stashed_billing_env = BILLING_ENV.to_h { |key| [ key, ENV[key] ] }
      BILLING_ENV.each { |key| ENV.delete(key) }
      @stashed_checkout = Billing.checkout
      Billing.checkout = FakeCheckout.new
    end
    base.teardown do
      @stashed_billing_env&.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
      Billing.checkout = @stashed_checkout
    end
  end

  def fake_checkout
    Billing.checkout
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
