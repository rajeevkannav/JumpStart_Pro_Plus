require "test_helper"

# /notifications and the bell in the app shell. A user only ever sees and
# marks their own notifications; anyone else's id is a 404 (never a 403),
# and so is a notification about an account the user has left.
class NotificationsTest < ActionDispatch::IntegrationTest
  setup do
    @one = users(:one)
    @two = users(:two)
  end

  def notify(user, account, role: "admin")
    RoleChangedNotifier.notify(account: account, recipient: user, role: role).notifications.sole
  end

  def unread_badge
    css_select("#notifications-bell [data-unread-count]").first&.text.to_s[/\d+/]&.to_i
  end

  # --- Signed out ----------------------------------------------------------

  test "signed-out visitors are sent to sign in from every action" do
    notification = notify(@one, accounts(:one_personal))

    get notifications_path
    assert_redirected_to new_session_path
    patch notification_path(notification)
    assert_redirected_to new_session_path
    patch mark_all_read_notifications_path
    assert_redirected_to new_session_path

    assert notification.reload.unread?
  end

  test "the signed-out app shell has no bell" do
    get root_path
    assert_select "#notifications-bell", count: 0
  end

  # --- Index ---------------------------------------------------------------

  test "lists the user's own notifications newest first with account names and links" do
    older = notify(@one, accounts(:one_personal), role: "member")
    travel 1.minute
    newer = notify(@one, accounts(:acme))
    notify(@two, accounts(:globex)) # someone else's

    sign_in_as @one
    get notifications_path
    assert_response :success
    assert_select "h1", "Notifications"

    ids = css_select("main li[id^=notification-]").map { |node| node["id"] }
    assert_equal [ "notification-#{newer.id}", "notification-#{older.id}" ], ids
    assert_select "#notification-#{newer.id}", text: /Acme/
    assert_select "#notification-#{newer.id} a[href=?]", account_path(accounts(:acme)), text: "Your role in Acme is now admin."
    assert_select "#notification-#{older.id}", text: /one@example\.com/
    assert_no_match "Globex", response.body
  end

  test "shows an empty state" do
    sign_in_as @one
    get notifications_path
    assert_response :success
    assert_select "main p", text: "You have no notifications."
  end

  test "notification messages render HTML as text" do
    acme = accounts(:acme)
    acme.update!(name: "<script>alert(1)</script>")
    notify(@one, acme)

    sign_in_as @one
    get notifications_path
    assert_select "main li script", count: 0
    assert_includes response.body, "&lt;script&gt;alert(1)&lt;/script&gt;"
  end

  # --- Bell ----------------------------------------------------------------

  test "the bell shows the unread count, hidden at 0, and the 5 newest" do
    sign_in_as @one
    get root_path
    assert_select "#notifications-bell"
    assert_nil unread_badge

    7.times { |i| travel(1.minute) { notify(@one, accounts(:acme), role: i.even? ? "admin" : "member") } }
    get root_path
    assert_equal 7, unread_badge
    assert_select "#notifications-bell li", count: 5
    assert_select "#notifications-bell a[href=?]", notifications_path, text: "View all notifications"
  end

  test "marking one read updates the badge count" do
    first = notify(@one, accounts(:acme))
    notify(@one, accounts(:one_personal))

    sign_in_as @one
    get notifications_path
    assert_equal 2, unread_badge

    patch notification_path(first)
    assert_redirected_to notifications_path
    follow_redirect!
    assert first.reload.read?
    assert_equal 1, unread_badge
    assert_select "#notification-#{first.id}", text: /Unread/, count: 0
  end

  test "mark all read clears the badge and only touches the user's own" do
    notify(@one, accounts(:acme))
    notify(@one, accounts(:one_personal))
    theirs = notify(@two, accounts(:globex))

    sign_in_as @one
    patch mark_all_read_notifications_path
    assert_redirected_to notifications_path
    follow_redirect!

    assert_nil unread_badge
    assert_equal 0, @one.visible_notifications.unread.count
    assert theirs.reload.unread?
  end

  # --- Authorization and isolation ----------------------------------------

  test "another user's notification is a 404 and stays unread" do
    theirs = notify(@two, accounts(:globex))

    sign_in_as @one
    patch notification_path(theirs)
    assert_response :not_found
    assert theirs.reload.unread?

    patch notification_path(0)
    assert_response :not_found
  end

  test "the owner of a notification can mark it read" do
    mine = notify(@two, accounts(:globex))

    sign_in_as @two
    patch notification_path(mine)
    assert_response :redirect
    assert mine.reload.read?
  end

  test "notifications about an account the user has left are hidden and 404" do
    acme = accounts(:acme)
    membership = acme.account_users.create!(user: @two, role: "member")
    notification = notify(@two, acme)

    sign_in_as @two
    get notifications_path
    assert_select "#notification-#{notification.id}"

    acme.remove_member!(membership)
    get notifications_path
    assert_select "#notification-#{notification.id}", count: 0
    assert_no_match "Acme", response.body
    assert_nil unread_badge

    patch notification_path(notification)
    assert_response :not_found
    assert notification.reload.unread?
  end

  test "users in the same account still only see their own notifications" do
    acme = accounts(:acme)
    acme.account_users.create!(user: @two, role: "member")
    mine = notify(@one, acme)
    theirs = notify(@two, acme, role: "member")

    sign_in_as @two
    post account_switch_path(acme)
    get notifications_path
    assert_select "#notification-#{theirs.id}"
    assert_select "#notification-#{mine.id}", count: 0
    assert_equal 1, unread_badge
  end

  test "deleting an account removes its notifications" do
    team = Account.create!(name: "Temp team", owner: @one, personal: false)
    team.account_users.create!(user: @one, role: "owner")
    notify(@one, team)

    assert_difference -> { Noticed::Notification.count }, -1 do
      team.destroy!
    end
  end
end
