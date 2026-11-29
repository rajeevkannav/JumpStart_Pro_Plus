module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    # An expired impersonation is never resumed (Impersonation ends it).
    def find_session_by_cookie(include_expired: false)
      found = Session.find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]
      found if found && (include_expired || !found.impersonation_expired?)
    end

    def request_authentication
      session[:return_to_after_authenticating] = request.url
      redirect_to new_session_path
    end

    def after_authentication_url
      session.delete(:return_to_after_authenticating) || root_url
    end

    def start_new_session_for(user)
      session.delete(:impersonator_session_id)
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
        Current.session = session
        cookies.signed.permanent[:session_id] = { value: session.id, httponly: true, same_site: :lax }
      end
    end

    # Two-factor sign-in: after a correct password a user with 2FA on is
    # not signed in yet. Only a signed, 5-minute token naming them is kept
    # in the (encrypted) Rails session until they enter a code.
    TWO_FACTOR_PENDING_KEY = :pending_two_factor_user
    TWO_FACTOR_PENDING_PURPOSE = :two_factor_sign_in
    TWO_FACTOR_PENDING_TTL = 5.minutes

    def start_two_factor_challenge_for(user)
      session[TWO_FACTOR_PENDING_KEY] = user.signed_id(purpose: TWO_FACTOR_PENDING_PURPOSE, expires_in: TWO_FACTOR_PENDING_TTL)
    end

    # The user waiting to finish signing in, or nil when there is none,
    # it expired or was tampered with, or 2FA was turned off meanwhile.
    def pending_two_factor_user
      token = session[TWO_FACTOR_PENDING_KEY]
      return if token.blank?

      user = User.active.find_signed(token, purpose: TWO_FACTOR_PENDING_PURPOSE)
      user if user&.two_factor_enabled?
    end

    def clear_two_factor_challenge
      session.delete(TWO_FACTOR_PENDING_KEY)
    end

    def terminate_session
      Current.session.destroy
      cookies.delete(:session_id)
    end
end
