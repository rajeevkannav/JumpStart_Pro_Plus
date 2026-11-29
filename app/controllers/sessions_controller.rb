class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  allow_search_indexing only: :new
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> {
    respond_to do |format|
      format.html { redirect_to new_session_path, alert: t("flashes.rate_limited") }
      format.json { render json: { error: t("flashes.rate_limited") }, status: :too_many_requests }
    end
  }

  def new
  end

  def create
    if user = User.active.authenticate_by(params.permit(:email_address, :password))
      if user.two_factor_enabled?
        start_two_factor_challenge_for user
        respond_to do |format|
          format.html { redirect_to new_session_two_factor_path }
          format.json { render json: { error: t("flashes.sessions.two_factor_required") }, status: :unauthorized }
        end
      else
        clear_two_factor_challenge
        start_new_session_for user
        redirect_to after_authentication_url
      end
    else
      respond_to do |format|
        format.html { redirect_to new_session_path, alert: t("flashes.sessions.invalid_credentials") }
        format.json { render json: { error: t("flashes.sessions.invalid_credentials_json") }, status: :unprocessable_entity }
      end
    end
  end

  # Signing out of an impersonated session stops the impersonation and
  # returns the staff member to their own session.
  def destroy
    if Current.session.impersonated?
      target = Current.session.user
      if end_impersonation(Current.session, action: "impersonation.stop")
        return redirect_to(staff_user_path(target), notice: t("flashes.sessions.impersonation_stopped", email: target.email_address), status: :see_other)
      end
    else
      terminate_session
    end
    redirect_to new_session_path
  end
end
