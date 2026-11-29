# Pushes a new notification to its recipient's open pages over Turbo Streams.
#
# The app shell subscribes with `turbo_stream_from Current.user, :notifications`,
# whose stream name is signed, so only the recipient's own pages receive these
# updates. For each new notification it:
#
#   - replaces the unread badge (#notifications-badge) with the new count
#   - prepends the notification to the dropdown (#notifications-bell-list)
#   - removes the "no notifications" line and refreshes the dropdown actions
#   - announces the message in the polite live region (#notifications-live)
#
# Notifications about an account the recipient has left are never visible
# (User#visible_notifications), so they are never broadcast either.
class NotificationBroadcast
  def self.stream_for(user)
    [ user, :notifications ]
  end

  def initialize(notification)
    @notification = notification
    @recipient = notification.recipient
  end

  def call
    return unless @recipient.is_a?(User)

    visible = @recipient.visible_notifications
    return unless visible.exists?(id: @notification.id)

    unread_count = visible.unread.count
    stream = self.class.stream_for(@recipient)

    Turbo::StreamsChannel.broadcast_replace_to(*stream, target: "notifications-badge",
      partial: "notifications/badge", locals: { unread_count: unread_count })
    Turbo::StreamsChannel.broadcast_prepend_to(*stream, target: "notifications-bell-list",
      partial: "notifications/bell_item", locals: { notification: @notification })
    Turbo::StreamsChannel.broadcast_remove_to(*stream, target: "notifications-bell-empty")
    Turbo::StreamsChannel.broadcast_replace_to(*stream, target: "notifications-bell-actions",
      partial: "notifications/bell_actions", locals: { unread_count: unread_count })
    Turbo::StreamsChannel.broadcast_update_to(*stream, target: "notifications-live",
      content: ERB::Util.html_escape(I18n.t("notifications.live.new", message: @notification.message)))
  end
end
