# The billing page of an account: its current plan, when it renews or ends,
# and the plans on offer.
#
#   GET /accounts/:account_id/billing
#
# Only the account's owner sees it. The account is looked up through
# Current.user.owned_accounts, so admins, members and other tenants get a
# 404 (never 403). While billing is off (no Stripe test keys, or live keys)
# the page answers 404 for everyone, signed in or not.
module Accounts
  class BillingsController < ApplicationController
    prepend_before_action :require_billing_enabled
    before_action :set_account

    def show
      @subscription = @account.active_subscription
      @plan = Plan.for(@account)
      @plans = Plan.available
    end

    private
      def require_billing_enabled
        raise ActiveRecord::RecordNotFound unless Billing.enabled?
      end

      def set_account
        @account = Current.user.owned_accounts.find(params[:account_id])
      end
  end
end
