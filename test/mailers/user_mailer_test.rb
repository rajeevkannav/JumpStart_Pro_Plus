require "test_helper"

class UserMailerTest < ActionMailer::TestCase
  test "email confirmation takes its subject and text from the locale file" do
    user = users(:one)
    mail = UserMailer.email_confirmation(user)

    assert_equal [ user.email_address ], mail.to
    assert_equal I18n.t("user_mailer.email_confirmation.subject"), mail.subject
    assert_equal "Confirm your email", mail.subject

    [ mail.text_part.body.to_s, mail.html_part.body.to_s ].each do |body|
      assert_match I18n.t("user_mailer.email_confirmation.heading"), body
      assert_match "http://example.com/email_confirmation", body
    end
    assert_match I18n.t("user_mailer.email_confirmation.welcome", email: user.email_address), mail.text_part.body.to_s
    assert_match I18n.t("user_mailer.email_confirmation.link"), mail.html_part.body.to_s
  end
end
