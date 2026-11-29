# Subscribing an account to a paid plan with Stripe Embedded Checkout.
#
#   GET /accounts/:account_id/checkout/new?plan=pro_monthly   pay for a plan
#   GET /accounts/:account_id/checkout?stripe_checkout_session_id=cs_...
#                                                             Stripe returns here
#
# Only the account's owner may check out: the account is looked up through
# Current.user.owned_accounts, so admins, members and other tenants get a
# 404. Sudo mode is required. Unknown, free or unpriced plans are a 404, and
# while billing is off (no Stripe test keys, or live keys) every action
# answers 404. An account with an active subscription can't start another.
module Accounts
  class CheckoutsController < ApplicationController
    prepend_before_action :require_billing_enabled
    before_action :set_account
    require_sudo
    before_action :refuse_second_subscription, only: :new
    rate_limit to: 10, within: 10.minutes, only: :new, with: -> {
      redirect_to account_billing_path(params[:account_id]), alert: "Too many checkout attempts. Try again later."
    }

    # Stripe.js runs only on these pages, on top of the app-wide policy in
    # config/initializers/content_security_policy.rb. js.stripe.com is the
    # only extra script source; the rest is what Embedded Checkout's iframe
    # and API calls need.
    content_security_policy do |policy|
      sources = ->(directive) { Array(policy.directives[directive]) }
      policy.script_src(*sources.("script-src"), Billing::STRIPE_JS_ORIGIN)
      policy.frame_src(*sources.("frame-src"), *Billing::STRIPE_FRAME_SOURCES)
      policy.connect_src(*sources.("connect-src"), *Billing::STRIPE_CONNECT_SOURCES)
      policy.img_src(*sources.("img-src"), "https://*.stripe.com")
    end

    def new
      @plan = Plan.available.find { |plan| plan.paid? && plan.id == params[:plan].to_s } || raise(ActiveRecord::RecordNotFound)
      @checkout = Billing.checkout.start(account: @account, plan: @plan, return_url: account_checkout_url(@account))
      @publishable_key = Billing.public_key
      response.headers["Cache-Control"] = "no-store"
    rescue StripeCheckout::Error => e
      Rails.logger.warn("[Billing] Checkout could not start for account #{@account.id}: #{e.class}")
      redirect_to account_billing_path(@account), alert: "Checkout couldn't start. Please try again."
    end

    def show
      session_id = params[:stripe_checkout_session_id].to_s
      subscription = Billing.checkout.complete(account: @account, session_id: session_id) if session_id.match?(/\A[A-Za-z0-9_]{1,255}\z/)

      if subscription && @account.active_subscription
        redirect_to account_billing_path(@account), notice: "Thanks! #{@account.name} is now on the #{Plan.for(@account).name} plan."
      else
        redirect_to account_billing_path(@account), alert: "We couldn't confirm that checkout. If you paid, your plan will update shortly."
      end
    rescue StripeCheckout::Error => e
      Rails.logger.warn("[Billing] Checkout could not be confirmed for account #{@account.id}: #{e.class}")
      redirect_to account_billing_path(@account), alert: "We couldn't confirm that checkout. If you paid, your plan will update shortly."
    end

    private
      def require_billing_enabled
        raise ActiveRecord::RecordNotFound unless Billing.enabled?
      end

      def set_account
        @account = Current.user.owned_accounts.find(params[:account_id])
      end

      def refuse_second_subscription
        return unless @account.active_subscription

        redirect_to account_billing_path(@account),
          notice: "#{@account.name} already has a subscription. An account can only have one."
      end
  end
end
