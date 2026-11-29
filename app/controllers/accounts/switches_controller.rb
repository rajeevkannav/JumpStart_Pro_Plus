# Switches the account this session works in (sessions.account_id).
#
#   POST /accounts/:account_id/switch
#
# The id is looked up through Current.user.accounts, so switching to an
# account the user doesn't belong to is a 404 and leaves the current account
# unchanged.
module Accounts
  class SwitchesController < ApplicationController
    rate_limit to: 30, within: 1.minute, only: :create, with: -> {
      redirect_to accounts_path, alert: t("flashes.rate_limited")
    }

    def create
      account = Current.user.accounts.find(params.require(:account_id))
      Current.session.update!(account: account)
      Current.account = account

      redirect_to current_account_path, notice: t("flashes.accounts.switches.switched", account: account.name)
    end
  end
end
