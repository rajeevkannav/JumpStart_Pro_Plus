require "test_helper"

# DatabaseSizeWatchdogJob notifies active staff (and nobody else) when the
# database is at or above the threshold, at most once a day.
class DatabaseSizeWatchdogJobTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  setup do
    @staff = User.create!(email_address: "staff@example.com", password: valid_password)
    @staff.update!(staff: true)
    @deleted_staff = User.create!(email_address: "gone-staff@example.com", password: valid_password)
    @deleted_staff.update!(staff: true)
    @deleted_staff.soft_delete!
  end

  def watchdog_notifications
    Noticed::Notification.where(type: "DatabaseSizeNotifier::Notification")
  end

  def run_watchdog(size_mb:, threshold_mb: 400)
    DatabaseSizeWatchdogJob.perform_now(size_bytes: size_mb * 1.megabyte, threshold_mb: threshold_mb)
  end

  test "below the threshold nobody is notified" do
    assert_no_difference -> { Noticed::Notification.count } do
      assert_nil run_watchdog(size_mb: 399)
    end
  end

  test "at the threshold only active staff are notified" do
    assert_difference -> { watchdog_notifications.count }, 1 do
      assert run_watchdog(size_mb: 400)
    end

    notification = watchdog_notifications.sole
    assert_equal @staff, notification.recipient
    assert_includes notification.message, "400.0 MB"
    assert_equal "Staff", notification.context_name
    [ users(:one), users(:two), @deleted_staff ].each do |user|
      assert_not watchdog_notifications.exists?(recipient: user), "#{user.email_address} should not be notified"
    end
  end

  test "notifies at most once a day while above the threshold" do
    run_watchdog(size_mb: 450)

    assert_no_difference -> { Noticed::Notification.count } do
      assert_nil run_watchdog(size_mb: 460)
      travel 23.hours
      assert_nil run_watchdog(size_mb: 470)
    end

    travel 2.hours
    assert_difference -> { watchdog_notifications.count }, 1 do
      run_watchdog(size_mb: 480)
    end
  end

  test "the notification is visible to staff only, and only while they are staff" do
    run_watchdog(size_mb: 500)
    notification = watchdog_notifications.sole

    assert @staff.visible_notifications.exists?(notification.id)
    @staff.update!(staff: false)
    assert_not @staff.reload.visible_notifications.exists?(notification.id)
  end

  test "is never emailed" do
    assert_no_enqueued_emails do
      run_watchdog(size_mb: 500)
    end
  end

  test "reads the live database size and threshold when none are given" do
    original = ENV["DATABASE_SIZE_WARN_MB"]
    ENV["DATABASE_SIZE_WARN_MB"] = "1"
    assert DatabaseSizeWatchdogJob.perform_now, "a test database is larger than 1 MB"
    assert_equal @staff, watchdog_notifications.sole.recipient
  ensure
    original.nil? ? ENV.delete("DATABASE_SIZE_WARN_MB") : ENV["DATABASE_SIZE_WARN_MB"] = original
  end
end
