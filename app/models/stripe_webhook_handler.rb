# Applies a verified Stripe event (a ::Stripe::Event) to the app's billing
# records. Called by StripeEvent#process!, once per event.
#
#   checkout.session.completed      syncs the session's subscription
#   customer.subscription.created   creates or updates the Pay::Subscription
#   customer.subscription.updated     from the subscription in the event
#   customer.subscription.deleted
#   invoice.payment_failed          flags the account (billing page banner)
#                                     and notifies its owner (once per invoice)
#   invoice.payment_succeeded       clears that flag
#   charge.succeeded                creates or updates the Pay::Charge
#   charge.failed                     (listed under "Invoices" on the
#   charge.refunded                   billing page); a succeeded charge's
#                                     PDF receipt is emailed once
#
# Events are matched to an account only through a Pay::Customer this app
# already created for it (Stripe customer id), so an event can never reach
# another tenant or attach a stranger's Stripe customer to an account.
# Unknown customers and other event types are ignored.
class StripeWebhookHandler
  EVENT_TYPES = %w[
    checkout.session.completed
    customer.subscription.created
    customer.subscription.updated
    customer.subscription.deleted
    invoice.payment_succeeded
    invoice.payment_failed
    charge.succeeded
    charge.failed
    charge.refunded
  ].freeze

  def self.handles?(event_type)
    EVENT_TYPES.include?(event_type.to_s)
  end

  # +checkout+ re-reads a subscription from Stripe for checkout sessions
  # (StripeCheckout; tests use a fake that never calls Stripe).
  def initialize(checkout: Billing.checkout)
    @checkout = checkout
  end

  def call(event)
    object = event.data.object

    case event.type
    when "checkout.session.completed" then checkout_completed(object)
    when "customer.subscription.created", "customer.subscription.updated" then sync_subscription(object)
    when "customer.subscription.deleted" then subscription_deleted(object)
    when "invoice.payment_failed" then payment_failed(object, Time.zone.at(event.created))
    when "invoice.payment_succeeded" then payment_succeeded(object)
    when "charge.succeeded" then charge_succeeded(object)
    when "charge.failed", "charge.refunded" then sync_charge(object)
    end
  end

  private
    attr_reader :checkout

    def checkout_completed(session)
      return unless session.mode == "subscription"

      subscription_id = stripe_id(session.subscription)
      customer = pay_customer(session.customer)
      return if subscription_id.blank? || customer.nil?
      # The session was started for one account (client_reference_id); it
      # must be the account that owns this Stripe customer.
      return if session.client_reference_id.present? && session.client_reference_id.to_s != customer.owner_id.to_s

      checkout.sync_subscription(subscription_id, customer: customer)
    end

    def sync_subscription(subscription)
      customer = pay_customer(subscription.customer) or return
      Pay::Stripe::Subscription.sync(subscription.id, object: subscription, customer: customer)
    end

    def subscription_deleted(subscription)
      customer = pay_customer(subscription.customer) or return
      Pay::Stripe::Subscription.sync(subscription.id, object: subscription, customer: customer)
      customer.owner.update!(payment_failed_at: nil)
    end

    # A failed renewal of a subscription the app knows. The first invoice of
    # a new subscription (status "incomplete") is handled by Checkout itself.
    def payment_failed(invoice, failed_at)
      customer = pay_customer(invoice.customer) or return
      subscription = customer.subscriptions.find_by(processor_id: invoice_subscription_id(invoice))
      return if subscription.nil? || subscription.status == "incomplete"

      customer.owner.update!(payment_failed_at: failed_at)
      PaymentFailedNotifier.notify_owner(customer.owner, invoice_id: invoice.id)
    end

    def payment_succeeded(invoice)
      customer = pay_customer(invoice.customer) or return
      customer.owner.update!(payment_failed_at: nil) if customer.owner.payment_failed_at?
    end

    # Records the charge, then emails its PDF receipt to the billing email
    # (once per charge, however often Stripe delivers the event).
    def charge_succeeded(charge)
      pay_charge = sync_charge(charge)
      ChargeReceipt.new(pay_charge).email_once if pay_charge && charge.status == "succeeded"
    end

    # Pay re-reads the charge's invoice from Stripe when it has a payment
    # intent (for the hosted invoice link and the subscription).
    def sync_charge(charge)
      customer = pay_customer(charge.customer) or return
      Pay::Stripe::Charge.sync(charge.id, object: charge, customer: customer)
    end

    # Only Stripe customers this app created for an account.
    def pay_customer(customer_id)
      customer = Pay::Stripe.find_pay_customer(stripe_id(customer_id))
      customer if customer&.owner.is_a?(Account) && customer.deleted_at.nil?
    end

    # Newer API versions keep the subscription under parent.subscription_details.
    def invoice_subscription_id(invoice)
      stripe_id(invoice.try(:parent).try(:subscription_details).try(:subscription) || invoice.try(:subscription))
    end

    # An id, whether Stripe sent the id or the expanded object.
    def stripe_id(value)
      value.is_a?(String) ? value.presence : value.try(:id)
    end
end
