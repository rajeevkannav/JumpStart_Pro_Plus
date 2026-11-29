require "test_helper"

# /whats_new shows published announcements to signed-in users; visiting it
# clears the unread dot on the "What's New" link in the app shell. Read state
# is per user: one user's visit never clears another user's dot.
class WhatsNewTest < ActionDispatch::IntegrationTest
  UNREAD_TEXT = "(unread announcements)".freeze

  def assert_unread_dot(present)
    assert_select "nav a[href=?]", whats_new_path, text: /What's New/
    assert_select "nav a[href=?]", whats_new_path, text: /#{Regexp.escape(UNREAD_TEXT)}/, count: present ? 1 : 0
  end

  test "signed-out visitors are sent to sign in" do
    get whats_new_path
    assert_redirected_to new_session_path
  end

  test "signed-out app shell has no What's New link" do
    get root_path
    assert_select "nav a[href=?]", whats_new_path, count: 0
  end

  test "signed-in users see published announcements newest first, never drafts or scheduled ones" do
    newer = Announcement.create!(title: "Faster billing", body: "Quicker checkout.", kind: "improvement", published_at: 1.hour.ago)

    sign_in_as users(:one)
    get whats_new_path
    assert_response :success
    assert_select "h1", "What's new"

    titles = css_select("article h2").map { |node| node.text.strip }
    assert_equal [ newer.title, announcements(:launched).title ], titles
    assert_select "##{dom_id(newer)}", text: /Improvement/
    assert_no_match "Secret upcoming feature", response.body
    assert_no_match "Scheduled maintenance notes", response.body
  end

  test "the unread dot appears for a new announcement and clears after visiting /whats_new" do
    user = users(:one)
    sign_in_as user
    get root_path
    assert_unread_dot(true)

    get whats_new_path
    assert_unread_dot(false)
    assert_not_nil user.reload.announcements_read_at

    get root_path
    assert_unread_dot(false)

    travel 1.minute do
      Announcement.create!(title: "Another one", body: "Hello.", kind: "new", published_at: Time.current)
      get root_path
      assert_unread_dot(true)
    end
  end

  test "drafts and scheduled announcements don't light the dot" do
    user = users(:one)
    user.update!(announcements_read_at: Time.current)
    Announcement.create!(title: "Draft", body: "Later.", kind: "new")
    Announcement.create!(title: "Soon", body: "Later.", kind: "new", published_at: 1.day.from_now)

    sign_in_as user
    get root_path
    assert_unread_dot(false)
  end

  test "one user's visit doesn't clear another user's dot" do
    sign_in_as users(:one)
    get whats_new_path
    delete session_path

    sign_in_as users(:two)
    get root_path
    assert_unread_dot(true)
    assert_nil users(:two).reload.announcements_read_at
  end

  test "announcement bodies render HTML as text" do
    Announcement.create!(title: "<b>Bold</b> title", body: "<script>alert('x')</script>\n\nSecond <img src=x onerror=alert(1)>",
                         kind: "fix", published_at: 1.minute.ago)

    sign_in_as users(:one)
    get whats_new_path
    assert_response :success
    assert_select "article script", count: 0
    assert_select "article img", count: 0
    assert_select "article b", count: 0
    assert_includes response.body, "&lt;script&gt;alert("
    assert_select "article p", text: "<script>alert('x')</script>"
    assert_select "article h2", text: "<b>Bold</b> title"
    assert_select "article p", text: /Second <img src=x onerror=alert\(1\)>/
  end
end
