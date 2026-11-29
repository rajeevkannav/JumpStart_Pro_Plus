# The signed-in user's in-app notifications (Noticed).
#
#   GET   /notifications                 newest first, with account names
#   PATCH /notifications/:id             marks one read
#   PATCH /notifications/mark_all_read   marks all of them read
#
# Every lookup goes through Current.user.visible_notifications, so another
# user's notification (or one about an account the user has left) is a 404,
# never a 403. Marking read redirects back, so the bell's unread count in
# the app shell is re-rendered with the new number.
class NotificationsController < ApplicationController
  PAGE_LIMIT = 50

  rate_limit to: 60, within: 1.minute, only: %i[ update mark_all_read ], with: -> {
    redirect_to notifications_path, alert: t("flashes.rate_limited")
  }

  def index
    @notifications = Current.user.visible_notifications.includes(event: :record)
      .order(created_at: :desc, id: :desc).limit(PAGE_LIMIT)
  end

  def update
    notification = Current.user.visible_notifications.find(params[:id])
    notification.mark_as_read! unless notification.read?

    redirect_back_or_to notifications_path, notice: t("flashes.notifications.marked_read")
  end

  def mark_all_read
    Current.user.visible_notifications.unread.mark_as_read

    redirect_back_or_to notifications_path, notice: t("flashes.notifications.all_marked_read")
  end
end
