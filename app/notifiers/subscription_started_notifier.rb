# Tells an account's owner that a subscription started. Runs after a
# Pay::Subscription is committed (see config/initializers/pay.rb), whichever
# way it arrived (the checkout return page or a Stripe webhook), and only
# when its status first becomes active or trialing. One notification per
# subscription, however often it is synced.
class SubscriptionStartedNotifier < ApplicationNotifier
  STARTED_STATUSES = %w[ active trialing ].freeze
  NOT_STARTED_STATUSES = [ nil, "incomplete", "incomplete_expired" ].freeze

  required_params :subscription_id, :plan_name

  def self.notify_if_started(subscription)
    return unless started?(subscription)

    account = subscription.customer&.owner
    return unless account.is_a?(Account)
    return if delivered_for?(:subscription_id, subscription.id)

    plan_name = Plan.find_by_price_id(subscription.processor_plan)&.name || Plan.unlisted.name
    notify(account: account, recipient: account.owner, subscription_id: subscription.id, plan_name: plan_name)
  end

  def self.started?(subscription)
    return false unless subscription.saved_change_to_status?

    before, after = subscription.saved_change_to_status
    STARTED_STATUSES.include?(after) && NOT_STARTED_STATUSES.include?(before)
  end

  notification_methods do
    def message
      I18n.t("notifiers.subscription_started.message", account: account&.name, plan: params[:plan_name])
    end

    def url
      account && Billing.enabled? ? account_billing_path(account) : super
    end
  end
end
