# Pages that mount Stripe's Embedded Checkout (plan checkout, support pack).
#
# Stripe.js runs only on these pages, on top of the app-wide policy in
# config/initializers/content_security_policy.rb. js.stripe.com is the only
# extra script source; the rest is what Embedded Checkout's iframe and API
# calls need. While billing is off every action answers 404.
module StripeEmbeddedCheckout
  extend ActiveSupport::Concern

  included do
    prepend_before_action :require_billing_enabled

    content_security_policy do |policy|
      sources = ->(directive) { Array(policy.directives[directive]) }
      policy.script_src(*sources.("script-src"), Billing::STRIPE_JS_ORIGIN)
      policy.frame_src(*sources.("frame-src"), *Billing::STRIPE_FRAME_SOURCES)
      policy.connect_src(*sources.("connect-src"), *Billing::STRIPE_CONNECT_SOURCES)
      policy.img_src(*sources.("img-src"), "https://*.stripe.com")
    end
  end

  private
    def require_billing_enabled
      raise ActiveRecord::RecordNotFound unless Billing.enabled?
    end
end
