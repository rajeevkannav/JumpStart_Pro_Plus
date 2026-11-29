require "test_helper"

class NotificationMailerTest < ActionMailer::TestCase
  setup do
    @user = users(:one)
    @notification = RoleChangedNotifier.notify(account: accounts(:acme), recipient: @user, role: "admin").notifications.sole
  end

  test "emails the notification with a link to it and to the email settings" do
    mail = NotificationMailer.with(notification: @notification).notification

    assert_equal [ @user.email_address ], mail.to
    assert_equal "Your role in Acme is now admin.", mail.subject
    assert_equal I18n.t("notification_mailer.notification.subject", message: I18n.t("notifiers.role_changed.admin", account: "Acme")), mail.subject
    assert_match I18n.t("notification_mailer.notification.why"), mail.text_part.body.to_s

    [ mail.text_part.body.to_s, mail.html_part.body.to_s ].each do |body|
      assert_match "Your role in Acme is now admin.", body
      assert_match "http://example.com/accounts/#{accounts(:acme).id}", body
      assert_match "http://example.com/settings/notifications", body
    end
  end

  test "sends nothing once the recipient has turned the type off" do
    @user.update_email_preferences!("role_changed" => "0")

    mail = NotificationMailer.with(notification: @notification).notification
    assert_nil mail.message.to
    assert_emails(0) { mail.deliver_now }
  end
end
