require "test_helper"

# Live bell updates: each new notification is broadcast over Turbo Streams to
# its recipient's own stream only, and the app shell subscribes to that
# signed stream on every page.
class NotificationBroadcastsTest < ActionDispatch::IntegrationTest
  include Turbo::Broadcastable::TestHelper

  setup do
    @one = users(:one)
    @two = users(:two)
  end

  def stream(user) = NotificationBroadcast.stream_for(user)

  def notify(user, account, role: "admin")
    RoleChangedNotifier.notify(account: account, recipient: user, role: role).notifications.sole
  end

  def broadcast_for(broadcasts, action, target)
    broadcasts.find { |node| node["action"] == action && node["target"] == target }
  end

  test "a new notification updates the badge, dropdown and live region on the recipient's stream only" do
    notify(@one, accounts(:one_personal), role: "member") # already there: badge goes from 1 to 2

    notification = nil
    broadcasts = capture_turbo_stream_broadcasts(stream(@one)) do
      assert_no_turbo_stream_broadcasts(stream(@two)) do
        notification = notify(@one, accounts(:acme))
      end
    end

    badge = broadcast_for(broadcasts, "replace", "notifications-badge")
    assert badge, "expected the badge to be replaced"
    assert_equal "2 unread", badge.css("[data-unread-count]").text.squish

    item = broadcast_for(broadcasts, "prepend", "notifications-bell-list")
    assert item, "expected the notification to be prepended to the dropdown"
    assert_equal "Your role in Acme is now admin.", item.css("a").text.strip
    assert_equal account_path(accounts(:acme)), item.css("a").first["href"]
    assert_equal ActionView::RecordIdentifier.dom_id(notification, :bell), item.css("li").first["id"]
    assert_includes item.text, "Unread"

    assert broadcast_for(broadcasts, "remove", "notifications-bell-empty")
    actions = broadcast_for(broadcasts, "replace", "notifications-bell-actions")
    assert_includes actions.text, "Mark all as read"
    live = broadcast_for(broadcasts, "update", "notifications-live")
    assert_equal "New notification: Your role in Acme is now admin.", live.text.strip
  end

  test "each recipient gets their own count on their own stream" do
    notify(@two, accounts(:globex))

    assert_turbo_stream_broadcasts stream(@two), count: 5 do
      assert_no_turbo_stream_broadcasts stream(@one) do
        notify(@two, accounts(:two_personal))
      end
    end
  end

  test "broadcast content is escaped" do
    accounts(:acme).update!(name: "<img src=x onerror=alert(1)>")

    broadcasts = capture_turbo_stream_broadcasts(stream(@one)) { notify(@one, accounts(:acme)) }

    item = broadcast_for(broadcasts, "prepend", "notifications-bell-list")
    assert_empty item.css("img")
    assert_includes item.text, "<img src=x onerror=alert(1)>"
    live = broadcast_for(broadcasts, "update", "notifications-live")
    assert_empty live.css("img")
  end

  test "a notification about an account the recipient doesn't belong to is not broadcast" do
    assert_no_turbo_stream_broadcasts stream(@one) do
      notify(@one, accounts(:globex))
    end
  end

  test "nothing is broadcast when the change that notified is rolled back" do
    assert_no_turbo_stream_broadcasts stream(@one) do
      ActiveRecord::Base.transaction do
        notify(@one, accounts(:acme))
        raise ActiveRecord::Rollback
      end
    end
    assert_equal 0, @one.notifications.count
  end

  test "an owner changing a member's role pushes the update to that member only" do
    acme = accounts(:acme)
    membership = acme.account_users.create!(user: @two, role: "member")

    sign_in_as @one
    post account_switch_path(acme)

    broadcasts = capture_turbo_stream_broadcasts(stream(@two)) do
      assert_no_turbo_stream_broadcasts stream(@one) do
        patch account_member_role_path(membership), params: { role: "admin" }
      end
    end
    assert_redirected_to account_members_path

    item = broadcast_for(broadcasts, "prepend", "notifications-bell-list")
    assert_equal "Your role in Acme is now admin.", item.css("a").text.strip
  end

  test "a refused role change broadcasts nothing" do
    sign_in_as @one
    post account_switch_path(accounts(:acme))

    assert_no_turbo_stream_broadcasts stream(@one) do
      patch account_member_role_path(account_users(:acme_owner)), params: { role: "member" }
    end
  end

  # --- Full page load --------------------------------------------------------

  test "the app shell subscribes to the signed-in user's own signed stream" do
    sign_in_as @one
    get root_path
    assert_response :success

    source = css_select("turbo-cable-stream-source[channel=NotificationsChannel]").sole
    assert_equal Turbo::StreamsChannel.signed_stream_name(stream(@one)), source["signed-stream-name"]
    assert_not_equal Turbo::StreamsChannel.signed_stream_name(stream(@two)), source["signed-stream-name"]
  end

  test "signed-out pages have no notification stream" do
    get new_session_path
    assert_select "turbo-cable-stream-source", count: 0
  end

  test "a full page load renders the badge, dropdown and live region the broadcasts target" do
    notification = notify(@one, accounts(:acme))

    sign_in_as @one
    get root_path

    assert_select "#notifications-badge [data-unread-count]", text: "1 unread"
    assert_select "#notifications-bell-list li##{ActionView::RecordIdentifier.dom_id(notification, :bell)} a",
      text: "Your role in Acme is now admin."
    assert_select "#notifications-bell-empty", count: 0
    assert_select "#notifications-bell-actions form", text: "Mark all as read"
    assert_select "#notifications-live[aria-live=polite]"
  end

  test "with no notifications the page renders the empty dropdown the broadcasts update" do
    sign_in_as @one
    get root_path

    assert_select "#notifications-badge"
    assert_select "#notifications-badge [data-unread-count]", count: 0
    assert_select "#notifications-bell-list"
    assert_select "#notifications-bell-empty", text: "You have no notifications."
    assert_select "#notifications-bell-actions form", count: 0
  end
end
