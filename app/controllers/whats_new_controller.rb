# GET /whats_new — published announcements, newest first, for any signed-in
# user. Visiting marks them all as read (clears the dot in the app shell).
class WhatsNewController < ApplicationController
  FEED_LIMIT = 50

  def show
    @announcements = Announcement.published.newest_first.limit(FEED_LIMIT)
    Current.user.update_column(:announcements_read_at, Time.current)
  end
end
