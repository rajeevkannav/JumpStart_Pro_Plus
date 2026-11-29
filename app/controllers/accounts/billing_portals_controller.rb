# Opens Stripe's hosted billing portal for an account, where the owner
# updates the card, downloads invoices or cancels the subscription.
#
#   POST /accounts/:account_id/billing_portal
#
# Only the account's owner may open it: the account is looked up through
# Current.user.owned_accounts, so admins, members and other tenants get a
# 404 (before any sudo prompt). Sudo mode is required. While billing is off
# (no Stripe test keys, or live keys) it answers 404. Stripe sends the owner
# back to the billing page.
module Accounts
  class BillingPortalsController < ApplicationController
    prepend_before_action :require_billing_enabled
    before_action :set_account
    require_sudo
    rate_limit to: 10, within: 10.minutes, only: :create, with: -> {
      redirect_to account_billing_path(params[:account_id]), alert: "Too many attempts to open the billing portal. Try again later."
    }

    def create
      url = Billing.portal.url_for(account: @account, return_url: account_billing_url(@account))
      redirect_to url, allow_other_host: true, status: :see_other
    rescue StripeBillingPortal::Error => e
      Rails.logger.warn("[Billing] Billing portal could not open for account #{@account.id}: #{e.class}")
      redirect_to account_billing_path(@account), alert: "The billing portal couldn't open. Please try again."
    end

    private
      def require_billing_enabled
        raise ActiveRecord::RecordNotFound unless Billing.enabled?
      end

      def set_account
        @account = Current.user.owned_accounts.find(params[:account_id])
      end

      # A POST can't be replayed by a redirect; come back to the billing page.
      def sudo_return_to
        account_billing_path(@account)
      end
  end
end
