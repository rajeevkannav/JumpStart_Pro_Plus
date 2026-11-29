require "test_helper"

class PasswordsMailerTest < ActionMailer::TestCase
  test "reset takes its subject and text from the locale file" do
    user = users(:one)
    mail = PasswordsMailer.reset(user)

    assert_equal [ user.email_address ], mail.to
    assert_equal I18n.t("passwords_mailer.reset.subject"), mail.subject
    assert_equal "Reset your password", mail.subject

    text = mail.text_part.body.to_s
    html = mail.html_part.body.to_s
    assert_match I18n.t("passwords_mailer.reset.intro_text"), text
    assert_match I18n.t("passwords_mailer.reset.link"), html
    [ text, html ].each do |body|
      assert_match "http://example.com/passwords/", body
      assert_match "This link will expire in", body
    end
  end
end
