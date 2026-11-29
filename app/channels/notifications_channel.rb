# The Turbo Streams channel behind the notification bell
# (`turbo_stream_from Current.user, :notifications, channel: NotificationsChannel`).
#
# Like Turbo::StreamsChannel it only streams from a signed stream name, so a
# name can't be forged. It also checks that the stream is the connected
# user's own: a valid signed name for someone else's stream (copied from
# their page, say) is still rejected. Broadcasts go through
# NotificationBroadcast using the same stream name.
class NotificationsChannel < ActionCable::Channel::Base
  extend Turbo::Streams::Broadcasts, Turbo::Streams::StreamName
  include Turbo::Streams::StreamName::ClassMethods

  def subscribed
    stream_name = verified_stream_name_from_params

    if stream_name.present? && stream_name == own_stream_name
      stream_from stream_name
    else
      reject
    end
  end

  private
    def own_stream_name
      return unless current_user

      self.class.verified_stream_name(self.class.signed_stream_name(NotificationBroadcast.stream_for(current_user)))
    end
end
