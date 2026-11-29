# Buying the one-time "Support pack" with Stripe Embedded Checkout
# (mode: payment).
#
#   GET /accounts/:account_id/support_pack/new    pay for the pack
#   GET /accounts/:account_id/support_pack?stripe_checkout_session_id=cs_...
#                                                 Stripe returns here
#
# Only the account's owner may buy it: the account is looked up through
# Current.user.owned_accounts, so admins, members and other tenants get a
# 404 (before any sudo prompt). Sudo mode is required. While billing is off,
# or STRIPE_PRICE_SUPPORT_PACK is missing, every action answers 404.
module Accounts
  class SupportPacksController < ApplicationController
    # 404 while billing is off; Stripe.js allowed on these pages only.
    include StripeEmbeddedCheckout
    prepend_before_action :require_support_pack
    before_action :set_account
    require_sudo
    rate_limit to: 10, within: 10.minutes, only: :new, with: -> {
      redirect_to account_billing_path(params[:account_id]), alert: "Too many checkout attempts. Try again later."
    }

    def new
      @checkout = Billing.checkout.start_payment(
        account: @account, price_id: SupportPack.price_id, product: SupportPack::PRODUCT,
        description: SupportPack::NAME, return_url: account_support_pack_url(@account)
      )
      @publishable_key = Billing.public_key
      response.headers["Cache-Control"] = "no-store"
    rescue StripeCheckout::Error => e
      Rails.logger.warn("[Billing] Support pack checkout could not start for account #{@account.id}: #{e.class}")
      redirect_to account_billing_path(@account), alert: "Checkout couldn't start. Please try again."
    end

    def show
      session_id = params[:stripe_checkout_session_id].to_s
      charge = Billing.checkout.complete_payment(account: @account, session_id: session_id, product: SupportPack::PRODUCT) if session_id.match?(/\A[A-Za-z0-9_]{1,255}\z/)

      if charge
        redirect_to account_billing_path(@account), notice: "Thanks! Your support pack is paid. Download the receipt below; it is also emailed to #{@account.email}."
      else
        redirect_to account_billing_path(@account), alert: "We couldn't confirm that payment. If you paid, it will appear here shortly."
      end
    rescue StripeCheckout::Error => e
      Rails.logger.warn("[Billing] Support pack payment could not be confirmed for account #{@account.id}: #{e.class}")
      redirect_to account_billing_path(@account), alert: "We couldn't confirm that payment. If you paid, it will appear here shortly."
    end

    private
      # SupportPack.available? also requires billing to be on.
      def require_support_pack
        raise ActiveRecord::RecordNotFound unless SupportPack.available?
      end

      def set_account
        @account = Current.user.owned_accounts.find(params[:account_id])
      end
  end
end
