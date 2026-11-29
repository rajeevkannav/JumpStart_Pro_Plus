# The billing page of an account: its current plan, when it renews or ends,
# the plans on offer, the one-time support pack (when its price is set), its
# invoices (Pay charges), PDF receipts and a button to Stripe's billing portal.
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

    # The most recent charges listed under "Invoices"; older ones are in
    # Stripe's billing portal.
    INVOICE_LIMIT = 24

    def show
      @subscription = @account.active_subscription
      @plan = Plan.for(@account)
      @plans = Plan.available
      @charges = @account.pay_charges.includes(:subscription).order(created_at: :desc, id: :desc).limit(INVOICE_LIMIT).to_a
      @receipt_charges = @charges.select { |charge| ChargeReceipt.available?(charge) }
      @support_pack_available = SupportPack.available?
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
