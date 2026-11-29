module Api
  module V1
    # Accounts the token's user belongs to, with their role in each. Always
    # looked up through the user's own memberships, so any other account is
    # a 404.
    class AccountsController < BaseController
      def index
        @memberships = memberships.order("accounts.personal DESC", "accounts.name", "accounts.id")
      end

      def show
        @membership = memberships.find_by!(account_id: params[:id])
      end

      private
        def memberships
          Current.user.account_users.joins(:account).includes(:account)
        end
    end
  end
end
