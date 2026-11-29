require "test_helper"

class NotificationPreferencesTest < ActiveSupport::TestCase
  test "defaults: email on for failed payments and role changes, off for the others" do
    preferences = NotificationPreferences.new({})

    assert_equal(
      { "payment_failed" => true, "role_changed" => true, "invitation_accepted" => false, "subscription_started" => false },
      preferences.to_h
    )
  end

  test "an existing user with nothing stored gets the defaults without a backfill" do
    user = users(:one)
    assert_equal({}, user.notification_preferences)

    assert user.email_notification?(PaymentFailedNotifier)
    assert user.email_notification?(RoleChangedNotifier)
    assert_not user.email_notification?(InvitationAcceptedNotifier)
    assert_not user.email_notification?(SubscriptionStartedNotifier)
  end

  test "stored switches override the defaults; unknown keys are ignored" do
    preferences = NotificationPreferences.new("role_changed" => false, "invitation_accepted" => true, "bogus" => true)

    assert_not preferences.email?("role_changed")
    assert preferences.email?("invitation_accepted")
    assert preferences.email?("payment_failed")
    assert_not preferences.email?("bogus")
  end

  test "merge keeps only known keys, casts form values and keeps keys not given" do
    merged = NotificationPreferences.new("payment_failed" => false).merge("role_changed" => "0", "subscription_started" => "1", "admin" => "1")

    assert_equal(
      { "payment_failed" => false, "role_changed" => false, "invitation_accepted" => false, "subscription_started" => true },
      merged
    )
  end

  test "key_for maps notifier and notification classes to keys" do
    assert_equal "role_changed", NotificationPreferences.key_for(RoleChangedNotifier)
    assert_equal "payment_failed", NotificationPreferences.key_for("PaymentFailedNotifier::Notification")
  end

  test "deleted and unconfirmed users are never emailed" do
    user = users(:one)
    user.update!(email_confirmed_at: nil)
    assert_not user.email_notification?(RoleChangedNotifier)

    user.update!(email_confirmed_at: Time.current, deleted_at: Time.current)
    assert_not user.email_notification?(RoleChangedNotifier)
  end
end
