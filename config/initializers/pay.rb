require Rails.root.join("lib/billing").to_s

# Pay (subscriptions) on Stripe, in test mode only. See lib/billing.rb.
#
# - Stripe is Pay's only processor, and only while Billing.enabled? (test
#   keys). Otherwise Pay has no processor and nothing reaches Stripe.
# - Pay's engine routes (/pay) aren't mounted; billing pages live under
#   /accounts/:account_id/billing and answer 404 while billing is off.
#   Stripe webhooks arrive at Pay's path, POST /pay/webhooks/stripe, served by
#   StripeWebhooksController (verified with STRIPE_WEBHOOK_SECRET, stored as a
#   Pay::Webhook, then applied by StripeWebhookHandler).
# - Tests use Pay's fake processor (set_payment_processor :fake_processor,
#   allow_fake: true), which never calls Stripe.

# Pay reads STRIPE_PRIVATE_KEY by default; this app uses STRIPE_SECRET_KEY.
module BillingStripeCredentials
  def private_key
    Billing.secret_key if Billing.enabled?
  end

  def public_key
    Billing.public_key if Billing.enabled?
  end

  def signing_secret
    Billing.webhook_secret if Billing.enabled?
  end
end
Pay::Stripe.extend(BillingStripeCredentials)

Pay.setup do |config|
  config.application_name = "JumpStart Pro Plus"
  config.business_name = "JumpStart Pro Plus"
  config.enabled_processors = Billing.enabled? ? %i[ stripe ] : []
  config.automount_routes = false
  # Pay's own emails stay off: the app emails PDF receipts itself (once per
  # charge, on charge.succeeded; see ChargeReceipt and ReceiptMailer).
  config.send_emails = false
end

# Notify the account owner when a subscription starts, however it was
# synced (checkout return page or webhook). See SubscriptionStartedNotifier.
ActiveSupport.on_load(:pay_subscription) do
  after_commit -> { SubscriptionStartedNotifier.notify_if_started(self) }, on: %i[ create update ]
end

Rails.application.config.after_initialize do
  Billing.warn_about_live_keys
end
