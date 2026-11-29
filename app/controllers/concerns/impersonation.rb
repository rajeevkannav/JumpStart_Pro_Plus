# Staff impersonation: a staff member signs in as another user for at most
# Session::IMPERSONATION_DURATION. The impersonated Session row names the
# staff member (impersonator_id); the staff member's own session id is kept
# in the encrypted Rails session so it can be restored when they stop, when
# the impersonation expires, or when they sign out.
#
# While impersonating, sudo is never granted (see Session#sudo? and
# RequireSudo), and every page shows a banner with a Stop button.
module Impersonation
  extend ActiveSupport::Concern

  IMPERSONATOR_SESSION_KEY = :impersonator_session_id

  included do
    # Runs before require_authentication so an expired impersonation is
    # ended before anything is done as the impersonated user.
    prepend_before_action :end_expired_impersonation
    helper_method :impersonating?
  end

  private
    def impersonating?
      resume_session&.impersonated? || false
    end

    # Switches this browser to a new session for +user+, keeping the staff
    # member's own session so it can be restored.
    def start_impersonation_of(user)
      staff_session = Current.session
      impersonated = Session.start_impersonation!(user: user, impersonator: staff_session.user,
        user_agent: request.user_agent, ip_address: request.remote_ip)

      session[IMPERSONATOR_SESSION_KEY] = staff_session.id
      cookies.signed.permanent[:session_id] = { value: impersonated.id, httponly: true, same_site: :lax }
      Current.session = impersonated
    end

    # Destroys +impersonated+ (a Session with an impersonator), records
    # +action+ in the staff audit log and switches back to the staff
    # member's own session. Returns the restored session, or nil when it no
    # longer exists (the browser is then signed out).
    def end_impersonation(impersonated, action:)
      staff = impersonated.impersonator
      staff_session = staff && Session.not_impersonated.find_by(id: session.delete(IMPERSONATOR_SESSION_KEY), user_id: staff.id)

      Session.transaction do
        impersonated.destroy!
        # Staff who lost the flag meanwhile can't be recorded (the log is staff-only).
        if staff&.staff?
          StaffAuditEvent.record!(staff: staff, action: action, target: impersonated.user,
            metadata: { "impersonated_email" => impersonated.user.email_address }, request: request)
        end
      end

      if staff_session
        cookies.signed.permanent[:session_id] = { value: staff_session.id, httponly: true, same_site: :lax }
      else
        cookies.delete(:session_id)
      end
      Current.session = staff_session
    end

    def end_expired_impersonation
      impersonated = find_session_by_cookie(include_expired: true)
      return unless impersonated&.impersonation_expired?

      target = impersonated.user
      if end_impersonation(impersonated, action: "impersonation.expired")
        redirect_to staff_user_path(target), alert: "Your impersonation of #{target.email_address} has expired.", status: :see_other
      else
        redirect_to new_session_path, alert: "Your impersonation has expired. Please sign in again.", status: :see_other
      end
    end

    # Sends a request for a sensitive action made while impersonating away.
    def refuse_while_impersonating
      redirect_to root_path, alert: "That isn't available while you're impersonating a user.", status: :see_other
    end
end
