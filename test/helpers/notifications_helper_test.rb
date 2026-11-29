require "test_helper"

class NotificationsHelperTest < ActionView::TestCase
  FakeNotification = Struct.new(:url)

  test "keeps in-app paths" do
    assert_equal "/accounts/1", notification_href(FakeNotification.new("/accounts/1"))
  end

  test "never links off-site" do
    [ "https://evil.example/x", "//evil.example/x", "javascript:alert(1)", nil ].each do |url|
      assert_equal notifications_path, notification_href(FakeNotification.new(url))
    end
  end
end
