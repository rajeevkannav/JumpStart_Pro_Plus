module Settings
  # Lists the GitHub/Google identities the current user can sign in with
  # and lets them disconnect one (sudo required). Everything goes through
  # Current.user.connected_accounts, so another user's id is a 404.
  class ConnectedAccountsController < ApplicationController
    require_sudo only: :destroy
    rate_limit to: 10, within: 3.minutes, only: :destroy, with: -> {
      redirect_to settings_connected_accounts_path, alert: t("flashes.rate_limited")
    }

    def index
      @connected_accounts = Current.user.connected_accounts.order(:provider)
      connected = @connected_accounts.map(&:provider)
      @available_providers = OauthProviders.enabled - connected
    end

    def destroy
      connected_account = Current.user.connected_accounts.find(params[:id])

      if Current.user.can_disconnect?(connected_account)
        connected_account.destroy!
        redirect_to settings_connected_accounts_path, notice: t("flashes.settings.connected_accounts.disconnected", provider: connected_account.provider_name)
      else
        redirect_to settings_connected_accounts_path,
          alert: t("flashes.settings.connected_accounts.only_sign_in", provider: connected_account.provider_name)
      end
    end

    private
      def sudo_return_to
        settings_connected_accounts_path
      end
  end
end
