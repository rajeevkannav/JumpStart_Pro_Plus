require "test_helper"

# Subscribing to the bell's stream: only the connected user's own stream,
# and only with a correctly signed name.
class NotificationsChannelTest < ActionCable::Channel::TestCase
  setup do
    @one = users(:one)
    @two = users(:two)
  end

  def signed(user) = Turbo::StreamsChannel.signed_stream_name(NotificationBroadcast.stream_for(user))

  test "a user subscribes to their own notifications stream" do
    stub_connection current_user: @one
    subscribe signed_stream_name: signed(@one)

    assert subscription.confirmed?
    assert_has_stream "#{@one.to_gid_param}:notifications"
  end

  test "a validly signed name for another user's stream is rejected" do
    stub_connection current_user: @one
    subscribe signed_stream_name: signed(@two)

    assert subscription.rejected?
    assert_no_streams
  end

  test "a forged or missing stream name is rejected" do
    stub_connection current_user: @one

    subscribe signed_stream_name: "#{signed(@one)}tampered"
    assert subscription.rejected?

    subscribe signed_stream_name: Base64.strict_encode64(@two.to_gid_param)
    assert subscription.rejected?

    subscribe
    assert subscription.rejected?
  end

  test "a connection without a user is rejected" do
    stub_connection current_user: nil
    subscribe signed_stream_name: signed(@one)

    assert subscription.rejected?
  end
end
