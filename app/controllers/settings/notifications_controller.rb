module Settings
  # The signed-in user's email switches, one per kind of notification.
  # A singular resource read and written only through Current.user, so no
  # id or user param can reach anyone else's preferences.
  class NotificationsController < ApplicationController
    rate_limit to: 20, within: 1.minute, only: :update, with: -> {
      redirect_to settings_notifications_path, alert: t("flashes.rate_limited")
    }

    def show
      @preferences = Current.user.email_preferences.to_h
    end

    def update
      Current.user.update_email_preferences!(preference_params)
      redirect_to settings_notifications_path, notice: t("flashes.settings.notifications.saved")
    end

    private
      def preference_params
        params.fetch(:email, {}).permit(*NotificationPreferences::KEYS)
      end
  end
end
