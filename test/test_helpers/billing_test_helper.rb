# Switches billing on and off by setting the Stripe env vars for one test.
# Every test starts with billing off (none of the vars set) and the vars are
# restored afterwards. Keys are random and built at runtime, so no key-like
# literal appears in the test suite, and nothing ever calls Stripe:
# subscriptions come from Pay's fake processor.
module BillingTestHelper
  BILLING_ENV = [
    Billing::PUBLIC_KEY_ENV, Billing::SECRET_KEY_ENV, Billing::WEBHOOK_SECRET_ENV,
    "STRIPE_PRICE_PRO_MONTHLY", "STRIPE_PRICE_PRO_YEARLY", SupportPack::PRICE_ENV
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
      return unless session && session[:mode].nil? && session[:account_id] == account.id

      @sessions.delete(session_id)
      account.set_payment_processor(:fake_processor, allow_fake: true)
      account.payment_processor.subscribe(plan: session[:price_id])
    end

    def last_session_id
      started.last&.fetch(:session_id)
    end

    # One-time payments (the support pack): #start_payment records a pending
    # session; #complete_payment (the return page) records a paid charge for
    # that same account and product through Pay's fake processor.
    def payments_started
      @payments_started ||= []
    end

    def start_payment(account:, price_id:, product:, description:, return_url:)
      id = "cs_test_#{SecureRandom.alphanumeric(24)}"
      @sessions[id] = { account_id: account.id, price_id: price_id, product: product, mode: "payment" }
      payments_started << { account: account, price_id: price_id, product: product, description: description, return_url: return_url, session_id: id }
      StripeCheckout::Session.new(id: id, client_secret: [ id, "secret", SecureRandom.alphanumeric(16) ].join("_"))
    end

    def complete_payment(account:, session_id:, product:)
      session = @sessions[session_id]
      return unless session && session[:mode] == "payment" && session[:account_id] == account.id && session[:product] == product

      @sessions.delete(session_id)
      account.set_payment_processor(:fake_processor, allow_fake: true) unless account.payment_processor&.processor == "fake_processor"
      account.payment_processor.charge(4900, currency: "usd", metadata: { "product" => product })
    end

    def last_payment_session_id
      payments_started.last&.fetch(:session_id)
    end

    # Subscriptions "on Stripe", keyed by id, for #sync_subscription (the
    # checkout.session.completed webhook). Values are subscription payloads.
    def stripe_subscriptions
      @stripe_subscriptions ||= {}
    end

    # Same as StripeCheckout#sync_subscription, but reads the subscription
    # from stripe_subscriptions instead of Stripe.
    def sync_subscription(subscription_id, customer:)
      payload = stripe_subscriptions.fetch(subscription_id)
      object = ::Stripe::Subscription.construct_from(payload.deep_symbolize_keys)
      Pay::Stripe::Subscription.sync(subscription_id, object: object, customer: customer)
    end
  end

  # Stands in for StripeBillingPortal in tests: records each request and
  # answers with a made-up test-mode portal URL. Nothing reaches Stripe.
  class FakePortal
    attr_reader :opened

    def initialize
      @opened = []
    end

    def url_for(account:, return_url:)
      url = "https://billing.stripe.com/p/session/test_#{SecureRandom.alphanumeric(24)}"
      @opened << { account: account, return_url: return_url, url: url }
      url
    end
  end

  def self.included(base)
    base.setup do
      @stashed_billing_env = BILLING_ENV.to_h { |key| [ key, ENV[key] ] }
      BILLING_ENV.each { |key| ENV.delete(key) }
      @stashed_checkout = Billing.checkout
      @stashed_portal = Billing.portal
      Billing.checkout = FakeCheckout.new
      Billing.portal = FakePortal.new
    end
    base.teardown do
      @stashed_billing_env&.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
      Billing.checkout = @stashed_checkout
      Billing.portal = @stashed_portal
    end
  end

  def fake_checkout
    Billing.checkout
  end

  def fake_portal
    Billing.portal
  end

  # A charge for +account+ through Pay's fake processor. +invoice_url+ is
  # stored the way Pay stores a Stripe invoice (data.stripe_invoice).
  def charge_with_fake_processor(account, amount: 1900, invoice_url: nil, created_at: Time.current, **attributes)
    account.set_payment_processor(:fake_processor, allow_fake: true) unless account.payment_processor&.processor == "fake_processor"
    data = invoice_url ? { stripe_invoice: { id: stripe_id("in"), hosted_invoice_url: invoice_url } } : {}
    account.payment_processor.charge(amount, currency: "usd", created_at: created_at, data: data, **attributes)
  end

  def hosted_invoice_url
    "https://invoice.stripe.com/i/acct_test/test_#{SecureRandom.alphanumeric(20)}"
  end

  # A charge payload as Stripe sends it (no payment intent, so Pay doesn't
  # look up its invoice on Stripe).
  def stripe_charge(customer:, amount: 1900, status: "succeeded", amount_refunded: 0, id: stripe_id("ch"), created: Time.current)
    {
      "id" => id, "object" => "charge", "customer" => customer.processor_id, "amount" => amount,
      "amount_refunded" => amount_refunded, "refunded" => amount_refunded.positive?, "currency" => "usd", "status" => status,
      "created" => created.to_i, "application_fee_amount" => nil, "metadata" => {}, "payment_intent" => nil,
      "receipt_url" => "https://pay.stripe.com/receipts/test_#{SecureRandom.alphanumeric(16)}", "livemode" => false,
      "payment_method_details" => { "type" => "card", "card" => { "brand" => "visa", "last4" => "4242", "exp_month" => 12, "exp_year" => 2030 } }
    }
  end

  def stripe_key(kind, mode)
    [ kind, mode, SecureRandom.alphanumeric(24) ].join("_")
  end

  # Test-mode keys, plus price ids for the paid plans and the support pack
  # (pass prices: [] to leave them unset).
  def enable_billing(prices: [ "STRIPE_PRICE_PRO_MONTHLY", "STRIPE_PRICE_PRO_YEARLY", SupportPack::PRICE_ENV ])
    ENV[Billing::PUBLIC_KEY_ENV] = stripe_key("pk", "test")
    ENV[Billing::SECRET_KEY_ENV] = stripe_key("sk", "test")
    prices.each { |key| ENV[key] = "price_#{SecureRandom.alphanumeric(14)}" }
  end

  def use_live_stripe_keys
    ENV[Billing::PUBLIC_KEY_ENV] = stripe_key("pk", "live")
    ENV[Billing::SECRET_KEY_ENV] = stripe_key("sk", "live")
  end

  # --- Webhooks ------------------------------------------------------------
  #
  # Events are built like Stripe's and signed with a random test secret, so
  # they go through the real signature check. Nothing reaches Stripe.

  # Billing on (test keys and prices) plus a webhook signing secret.
  def enable_stripe_webhooks
    enable_billing
    ENV[Billing::WEBHOOK_SECRET_ENV] = [ "whsec", SecureRandom.alphanumeric(32) ].join("_")
  end

  def stripe_id(prefix)
    "#{prefix}_test_#{SecureRandom.alphanumeric(14)}"
  end

  # A Stripe customer for +account+, as StripeCheckout would have created it.
  def stripe_customer_for(account)
    account.add_payment_processor(:stripe, processor_id: stripe_id("cus"))
  end

  def stripe_event(type, object, id: stripe_id("evt"), created: Time.current, livemode: false)
    {
      "id" => id, "object" => "event", "api_version" => "2025-09-30.clover", "type" => type,
      "created" => created.to_i, "livemode" => livemode, "pending_webhooks" => 1,
      "request" => { "id" => nil, "idempotency_key" => nil },
      "data" => { "object" => object }
    }
  end

  # A subscription payload as Stripe sends it (only the fields Pay reads
  # need to be right).
  def stripe_subscription(customer:, plan_id: "pro_monthly", id: stripe_id("sub"), status: "active",
                          period_start: Time.current, period_end: 1.month.from_now,
                          cancel_at_period_end: false, ended_at: nil)
    price = Plan.find(plan_id).price_id || raise(ArgumentError, "#{plan_id} has no price id set")
    item = {
      "id" => stripe_id("si"), "object" => "subscription_item", "quantity" => 1,
      "current_period_start" => period_start.to_i, "current_period_end" => period_end.to_i,
      "price" => { "id" => price, "object" => "price", "recurring" => { "interval" => "month", "usage_type" => "licensed" } }
    }
    {
      "id" => id, "object" => "subscription", "customer" => customer.processor_id, "status" => status,
      "created" => period_start.to_i, "application_fee_percent" => nil, "metadata" => {},
      "items" => { "object" => "list", "data" => [ item ], "has_more" => false, "url" => "/v1/subscription_items?subscription=#{id}" },
      "pause_collection" => nil, "trial_end" => nil, "ended_at" => ended_at&.to_i, "cancel_at" => nil,
      "cancel_at_period_end" => cancel_at_period_end, "canceled_at" => (cancel_at_period_end || ended_at) ? Time.current.to_i : nil,
      "default_payment_method" => nil, "latest_invoice" => stripe_id("in"), "livemode" => false
    }
  end

  def stripe_checkout_session(customer:, subscription_id:, client_reference_id: customer.owner_id.to_s)
    {
      "id" => stripe_id("cs"), "object" => "checkout.session", "mode" => "subscription", "status" => "complete",
      "payment_status" => "paid", "customer" => customer.processor_id, "subscription" => subscription_id,
      "client_reference_id" => client_reference_id, "payment_intent" => nil, "livemode" => false
    }
  end

  def stripe_invoice(customer:, subscription_id:, status: "open")
    {
      "id" => stripe_id("in"), "object" => "invoice", "customer" => customer.processor_id, "status" => status,
      "billing_reason" => "subscription_cycle", "livemode" => false,
      "parent" => { "type" => "subscription_details", "subscription_details" => { "subscription" => subscription_id } }
    }
  end

  # The Stripe-Signature header for +payload+ (a JSON string).
  def stripe_signature(payload, secret: ENV[Billing::WEBHOOK_SECRET_ENV], timestamp: Time.current)
    signature = ::Stripe::Webhook::Signature.compute_signature(timestamp, payload, secret)
    ::Stripe::Webhook::Signature.generate_header(timestamp, signature)
  end

  # Posts +event+ (a Hash) to the webhook endpoint, signed unless a
  # signature is given (pass nil to send none).
  def post_stripe_event(event, signature: :sign)
    payload = event.is_a?(String) ? event : event.to_json
    headers = { "Content-Type" => "application/json" }
    signature = stripe_signature(payload) if signature == :sign
    headers["Stripe-Signature"] = signature if signature
    post stripe_webhook_path, params: payload, headers: headers
  end

  # Posts +event+ and runs the job it queues, like production does.
  def deliver_stripe_event(event)
    perform_enqueued_jobs { post_stripe_event(event) }
  end

  # Subscribes +account+ to +plan_id+ through Pay's fake processor.
  def subscribe_with_fake_processor(account, plan_id, **options)
    price = Plan.find(plan_id).price_id || raise(ArgumentError, "#{plan_id} has no price id set")
    account.set_payment_processor(:fake_processor, allow_fake: true)
    account.payment_processor.subscribe(plan: price, **options)
  end
end
