module Settings
  # Lists where the current user is signed in and lets them revoke other
  # sessions. Everything is scoped through Current.user, so another user's
  # session id raises RecordNotFound (404). Sessions in which staff
  # impersonate the user aren't the user's own, so they're left out (and
  # can't be revoked from here).
  class SessionsController < ApplicationController
    require_sudo only: %i[ destroy destroy_others ]

    def index
      @sessions = Current.user.sessions.not_impersonated.order(created_at: :desc)
    end

    def destroy
      other_sessions.find(params[:id]).destroy
      redirect_to settings_sessions_path, notice: t("flashes.settings.sessions.signed_out")
    end

    def destroy_others
      other_sessions.destroy_all
      redirect_to settings_sessions_path, notice: t("flashes.settings.sessions.others_signed_out")
    end

    private
      def sudo_return_to
        settings_sessions_path
      end

      def other_sessions
        Current.user.sessions.not_impersonated.where.not(id: Current.session.id)
      end
  end
end
