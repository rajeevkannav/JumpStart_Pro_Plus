require "test_helper"

class AnnouncementTest < ActiveSupport::TestCase
  test "requires a title, a body and a known kind" do
    announcement = Announcement.new(kind: "rumour")
    assert_not announcement.valid?
    assert announcement.errors.added?(:title, :blank)
    assert announcement.errors.added?(:body, :blank)
    assert announcement.errors.of_kind?(:kind, :inclusion)
  end

  test "published excludes drafts and future announcements" do
    published = Announcement.published
    assert_includes published, announcements(:launched)
    assert_not_includes published, announcements(:draft)
    assert_not_includes published, announcements(:scheduled)
  end

  test "unread_by? is true until the user has read past the newest published announcement" do
    user = users(:one)
    assert Announcement.unread_by?(user), "never-read users have unread announcements"

    user.update!(announcements_read_at: Time.current)
    assert_not Announcement.unread_by?(user)

    Announcement.create!(title: "Faster pages", body: "Snappier.", kind: "improvement", published_at: 1.hour.from_now)
    assert_not Announcement.unread_by?(user), "a scheduled announcement isn't unread before it goes live"

    Announcement.create!(title: "Bug squashed", body: "Fixed.", kind: "fix", published_at: Time.current)
    assert Announcement.unread_by?(user)
  end

  test "unread_by? is false with no user or no published announcements" do
    assert_not Announcement.unread_by?(nil)
    Announcement.published.delete_all
    assert_not Announcement.unread_by?(users(:one))
  end
end
