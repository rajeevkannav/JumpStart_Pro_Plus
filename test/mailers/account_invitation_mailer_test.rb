require "test_helper"

class AccountInvitationMailerTest < ActionMailer::TestCase
  test "invite has text and HTML parts with the acceptance link" do
    invitation = accounts(:acme).invitations.create!(email_address: "new@example.com", invited_by: users(:one))
    mail = AccountInvitationMailer.invite(invitation)

    assert_equal [ "new@example.com" ], mail.to
    assert_match "Acme", mail.subject
    assert_equal I18n.t("account_invitation_mailer.invite.subject", account: "Acme", app_name: I18n.t("app_name")), mail.subject
    assert_equal "You've been invited to join Acme on JumpStart Pro Plus", mail.subject
    assert_match I18n.t("account_invitation_mailer.invite.accept_text"), mail.text_part.body.to_s
    assert_match I18n.t("account_invitation_mailer.invite.accept"), mail.html_part.body.to_s
    url = "http://example.com/invitations/#{invitation.token}"
    assert_match url, mail.text_part.body.to_s
    assert_match url, mail.html_part.body.to_s
    assert_match "one@example.com", mail.text_part.body.to_s
  end
end
