module Sessions
  # Second step of sign-in for users with two-factor authentication on.
  # SessionsController#create checks the password and leaves a signed,
  # 5-minute token naming the user in the Rails session; this controller
  # asks for a TOTP code or an unused recovery code and only then starts the
  # real session. The user always comes from that token, never from params.
  class TwoFactorsController < ApplicationController
    ATTEMPTS = 10
    WINDOW = 5.minutes

    allow_unauthenticated_access
    before_action :require_pending_user

    # Declared after require_pending_user, so expired challenges are sent
    # back to sign in without counting against the limits.
    rate_limit to: ATTEMPTS, within: WINDOW, only: :create, name: "ip", with: :too_many_attempts
    rate_limit to: ATTEMPTS, within: WINDOW, only: :create, name: "user", by: -> { "user-#{@pending_user.id}" }, with: :too_many_attempts

    def new
    end

    def create
      if @pending_user.verify_two_factor(params[:code])
        clear_two_factor_challenge
        start_new_session_for @pending_user
        redirect_to after_authentication_url
      else
        flash.now[:alert] = "That code didn't match. Enter a code from your authenticator app or an unused recovery code."
        render :new, status: :unprocessable_entity
      end
    end

    private
      def require_pending_user
        @pending_user = pending_two_factor_user
        return if @pending_user

        clear_two_factor_challenge
        redirect_to new_session_path, alert: "Your sign-in timed out. Please sign in again."
      end

      def too_many_attempts
        flash.now[:alert] = "Too many attempts. Wait a few minutes and try again."
        render :new, status: :too_many_requests
      end
  end
end
