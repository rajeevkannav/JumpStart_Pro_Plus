# DELETE /impersonation — stops the impersonation this browser is in and
# returns the staff member to their own session, on the impersonated user's
# staff page. Anyone not in an impersonated session gets a 404.
class ImpersonationsController < ApplicationController
  allow_unauthenticated_access
  before_action -> { raise ActiveRecord::RecordNotFound unless impersonating? }

  def destroy
    target = Current.session.user

    if end_impersonation(Current.session, action: "impersonation.stop")
      redirect_to staff_user_path(target), notice: t("flashes.sessions.impersonation_stopped", email: target.email_address), status: :see_other
    else
      redirect_to new_session_path, notice: t("flashes.impersonation.stopped_sign_in"), status: :see_other
    end
  end
end
