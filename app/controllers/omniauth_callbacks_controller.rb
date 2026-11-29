# Where GitHub and Google send people back after OmniAuth's request phase
# (which is POST-only and CSRF-checked). The identity always comes from
# request.env["omniauth.auth"], set by the OmniAuth middleware, never from
# params.
#
# Signed out:
# * an existing connection signs that user in (2FA still applies);
# * a verified email that already belongs to a user is NOT linked: they
#   must sign in and connect from settings, so nobody can take over an
#   account by controlling an email at a provider;
# * otherwise a new user (with a personal account) is created, email
#   confirmed, without a password.
#
# Signed in:
# * their own connection re-confirms who they are (sudo), which is how
#   users without a password confirm sensitive actions;
# * a new identity is connected to them, if they're in sudo mode.
class OmniauthCallbacksController < ApplicationController
  allow_unauthenticated_access
  before_action :require_enabled_provider, only: :create
  before_action :require_auth_hash, only: :create

  rate_limit to: 10, within: 3.minutes, only: :create, with: -> {
    redirect_to (authenticated? ? settings_connected_accounts_path : new_session_path), alert: t("flashes.rate_limited")
  }

  def create
    connection = ConnectedAccount.find_by(provider: @auth.provider.to_s, uid: @auth.uid.to_s)

    if impersonating?
      # Neither confirming (sudo) nor connecting an identity while impersonating.
      refuse_while_impersonating
    elsif authenticated?
      connect_or_confirm(connection)
    elsif connection
      sign_in_with(connection.user)
    else
      sign_up
    end
  end

  def failure
    path = authenticated? ? settings_connected_accounts_path : new_session_path
    redirect_to path, alert: t("flashes.oauth.cancelled")
  end

  private
    def require_enabled_provider
      raise ActiveRecord::RecordNotFound unless OauthProviders.enabled?(params[:provider])
    end

    def require_auth_hash
      @auth = request.env["omniauth.auth"]
      return if @auth.present? && @auth.provider.to_s == params[:provider] && @auth.uid.present?

      redirect_to new_session_path, alert: t("flashes.oauth.failed")
    end

    def provider_name
      OauthProviders.name_for(@auth.provider)
    end

    def sign_in_with(user)
      if user.deleted?
        return redirect_to(new_session_path, alert: t("flashes.oauth.deleted_user"))
      end

      if user.two_factor_enabled?
        start_two_factor_challenge_for user
        redirect_to new_session_two_factor_path
      else
        clear_two_factor_challenge
        start_new_session_for user
        redirect_to after_authentication_url
      end
    end

    def sign_up
      email = OauthProviders.verified_email(@auth)
      if email.blank?
        return redirect_to(new_session_path, alert: t("flashes.oauth.no_verified_email", provider: provider_name))
      end

      if User.exists?(email_address: email.strip.downcase)
        return redirect_to(new_session_path, alert: t("flashes.oauth.email_taken", provider: provider_name))
      end

      user = User.create_from_oauth!(email: email, provider: @auth.provider.to_s, uid: @auth.uid.to_s)
      start_new_session_for user
      redirect_to after_authentication_url, notice: t("flashes.oauth.signed_up", provider: provider_name)
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
      redirect_to new_session_path, alert: t("flashes.oauth.sign_up_failed", provider: provider_name)
    end

    def connect_or_confirm(connection)
      if connection&.user_id == Current.user.id
        Current.session.sudo!
        redirect_to safe_return_to(request.env["omniauth.origin"]) || settings_connected_accounts_path,
          notice: t("flashes.oauth.confirmed", provider: provider_name)
      elsif connection
        redirect_to settings_connected_accounts_path, alert: t("flashes.oauth.connected_elsewhere", provider: provider_name)
      elsif !Current.session.sudo?
        redirect_to new_sudo_path(return_to: settings_connected_accounts_path),
          alert: t("flashes.oauth.confirm_first", provider: provider_name)
      else
        connect
      end
    end

    def connect
      Current.user.connected_accounts.create!(
        provider: @auth.provider.to_s, uid: @auth.uid.to_s, email: OauthProviders.verified_email(@auth)
      )
      redirect_to settings_connected_accounts_path, notice: t("flashes.oauth.connected", provider: provider_name)
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
      redirect_to settings_connected_accounts_path, alert: t("flashes.oauth.already_connected", provider: provider_name)
    end
end
