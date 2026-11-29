# POST /staff/users/:user_id/impersonation — a staff member starts acting as
# another user for Session::IMPERSONATION_DURATION (see Impersonation).
# Staff only (everyone else, signed in or not, gets a 404, for existing and
# missing ids alike), sudo required, rate limited. Refused for yourself,
# other staff and deleted users. An impersonated session is never a staff
# session, so it can't start another impersonation.
module Staff
  class ImpersonationsController < ApplicationController
    require_staff
    before_action -> { raise ActiveRecord::RecordNotFound if impersonating? }
    require_sudo
    rate_limit to: 10, within: 10.minutes, with: -> {
      redirect_to staff_user_path(params[:user_id]), alert: t("flashes.staff.impersonations.rate_limited"), status: :see_other
    }

    def create
      user = User.find(params[:user_id])

      if (refusal = refusal_for(user))
        return redirect_to(staff_user_path(user), alert: refusal, status: :see_other)
      end

      staff = Current.user
      start_impersonation_of(user)
      StaffAuditEvent.record!(staff: staff, action: "impersonation.start", target: user,
        metadata: { "impersonated_email" => user.email_address }, request: request)
      redirect_to root_path, notice: t("flashes.staff.impersonations.started", email: user.email_address), status: :see_other
    end

    private
      def refusal_for(user)
        if user == Current.user
          t("flashes.staff.impersonations.self")
        elsif user.staff?
          t("flashes.staff.impersonations.staff")
        elsif user.deleted?
          t("flashes.staff.impersonations.deleted")
        end
      end

      def sudo_return_to
        staff_user_path(params[:user_id])
      end
  end
end
