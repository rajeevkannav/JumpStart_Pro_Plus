# Stripe Embedded Checkout for subscriptions and one-time payments, through Pay.
#
#   checkout = Billing.checkout                       # a StripeCheckout
#   session  = checkout.start(account:, plan:, return_url:)
#   session.client_secret                             # for Stripe.js
#   checkout.complete(account:, session_id:)          # syncs the subscription
#
#   checkout.start_payment(account:, price_id:, product:, description:, return_url:)
#   checkout.complete_payment(account:, session_id:, product:)  # syncs the charge
#
# The account is the Stripe customer and the session's client_reference_id,
# so #complete only syncs a session that was started for that same account.
# Tests swap in a fake with the same interface (see BillingTestHelper) and
# never reach Stripe.
class StripeCheckout
  Session = Data.define(:id, :client_secret)

  class Error < StandardError; end

  # Creates an embedded Checkout Session in subscription mode for +plan+.
  # Stripe appends ?stripe_checkout_session_id=... to +return_url+ (via Pay).
  def start(account:, plan:, return_url:)
    account.set_payment_processor(:stripe)
    session = account.payment_processor.checkout(
      mode: "subscription",
      ui_mode: "embedded_page",
      line_items: plan.price_id,
      client_reference_id: account.id.to_s,
      return_url: return_url
    )
    Session.new(id: session.id, client_secret: session.client_secret)
  rescue Pay::Error, ::Stripe::StripeError => e
    raise Error, e.message
  end

  # Syncs the subscription of a completed session that belongs to +account+.
  # Returns the Pay::Subscription, or nil when the session isn't this
  # account's or isn't complete yet.
  def complete(account:, session_id:)
    customer = account.payment_processor
    return unless customer&.processor == "stripe" && customer.processor_id.present?

    session = Pay::Stripe.client.v1.checkout.sessions.retrieve(session_id)
    return unless session.mode == "subscription" && session.status == "complete"
    return unless session.client_reference_id == account.id.to_s && session.customer == customer.processor_id

    Pay::Stripe.sync_checkout_session(session_id)
    account.active_subscription
  rescue ::Stripe::InvalidRequestError
    nil
  rescue Pay::Error, ::Stripe::StripeError => e
    raise Error, e.message
  end

  # Creates an embedded Checkout Session in payment mode (a one-time
  # purchase) for +price_id+. The payment is tagged with +product+ and
  # described as +description+, which carry over to its charge.
  def start_payment(account:, price_id:, product:, description:, return_url:)
    account.set_payment_processor(:stripe)
    session = account.payment_processor.checkout(
      mode: "payment",
      ui_mode: "embedded_page",
      line_items: price_id,
      client_reference_id: account.id.to_s,
      return_url: return_url,
      metadata: { product: product },
      payment_intent_data: { description: description, metadata: { product: product, account_id: account.id.to_s } }
    )
    Session.new(id: session.id, client_secret: session.client_secret)
  rescue Pay::Error, ::Stripe::StripeError => e
    raise Error, e.message
  end

  # Records the charge of a paid payment-mode session that belongs to
  # +account+ and was started for +product+. Returns the Pay::Charge, or nil
  # when the session isn't this account's, isn't for +product+ or isn't paid.
  def complete_payment(account:, session_id:, product:)
    customer = account.payment_processor
    return unless customer&.processor == "stripe" && customer.processor_id.present?

    session = Pay::Stripe.client.v1.checkout.sessions.retrieve(session_id, { expand: [ "payment_intent.latest_charge" ] })
    return unless session.mode == "payment" && session.status == "complete" && session.payment_status == "paid"
    return unless session.client_reference_id == account.id.to_s && session.customer == customer.processor_id
    return unless session.metadata.try(:[], :product) == product

    charge_id = session.payment_intent.try(:latest_charge).try(:id)
    Pay::Stripe::Charge.sync(charge_id, customer: customer) if charge_id
  rescue ::Stripe::InvalidRequestError
    nil
  rescue Pay::Error, ::Stripe::StripeError => e
    raise Error, e.message
  end

  # Re-reads a subscription from Stripe and stores it for +customer+ (a
  # Pay::Customer). Used by the checkout.session.completed webhook, whose
  # payload only carries the subscription id.
  def sync_subscription(subscription_id, customer:)
    Pay::Stripe::Subscription.sync(subscription_id, customer: customer)
  end
end
