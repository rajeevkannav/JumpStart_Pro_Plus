# Stripe's hosted billing portal, through Pay.
#
#   Billing.portal.url_for(account: account, return_url: billing_url)
#   # => "https://billing.stripe.com/p/session/test_..."
#
# The account is the Stripe customer: a portal session only ever shows that
# account's subscription, payment methods and invoices. The owner can update
# their card, download invoices or cancel there; Stripe's webhooks bring the
# changes back (StripeWebhookHandler). Tests swap in a fake with the same
# interface (see BillingTestHelper) and never reach Stripe.
class StripeBillingPortal
  class Error < StandardError; end

  # A new portal session for +account+ that returns to +return_url+. Raises
  # Error when Stripe fails or answers with something other than a Stripe
  # https URL.
  def url_for(account:, return_url:)
    account.set_payment_processor(:stripe) unless account.payment_processor.is_a?(Pay::Stripe::Customer)
    url = account.payment_processor.billing_portal(return_url: return_url).url
    raise Error, "unexpected billing portal URL" unless Billing.stripe_url?(url)

    url
  rescue Pay::Error, ::Stripe::StripeError => e
    raise Error, e.message
  end
end
