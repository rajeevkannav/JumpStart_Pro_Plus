module NotificationsHelper
  # Where a notification links to. Notifiers build their URL from path
  # helpers, so it is always a path in this app; anything else (an absolute
  # or protocol-relative URL) falls back to the notifications page.
  def notification_href(notification)
    url = notification.url.to_s
    url.start_with?("/") && !url.start_with?("//") ? url : notifications_path
  end
end
