# Tells an account's owner that a subscription renewal payment failed (from
# the invoice.payment_failed webhook, see StripeWebhookHandler). One
# notification per failed invoice: Stripe's automatic retries of the same
# invoice don't notify again.
class PaymentFailedNotifier < ApplicationNotifier
  required_params :invoice_id

  def self.notify_owner(account, invoice_id:)
    return if invoice_id.blank? || delivered_for?(:invoice_id, invoice_id)

    notify(account: account, recipient: account.owner, invoice_id: invoice_id.to_s)
  end

  notification_methods do
    def message
      I18n.t("notifiers.payment_failed.message", account: account&.name)
    end

    def url
      account && Billing.enabled? ? account_billing_path(account) : super
    end
  end
end
