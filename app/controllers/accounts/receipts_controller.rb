# Downloads the PDF receipt of one of an account's successful charges.
#
#   GET /accounts/:account_id/billing/receipts/:id.pdf
#
# Only the account's owner may download it: the account is looked up through
# Current.user.owned_accounts and the charge through that account's own
# charges, so admins, members, other tenants and charges of other accounts
# all get a 404. Failed or pending charges have no receipt (404). While
# billing is off it answers 404 for everyone.
module Accounts
  class ReceiptsController < ApplicationController
    prepend_before_action :require_billing_enabled
    before_action :set_account

    def show
      charge = @account.pay_charges.find(params[:id])
      raise ActiveRecord::RecordNotFound unless ChargeReceipt.available?(charge)

      receipt = ChargeReceipt.new(charge)
      response.headers["Cache-Control"] = "private, no-store"
      send_data receipt.render, filename: receipt.filename, type: "application/pdf", disposition: "attachment"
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
