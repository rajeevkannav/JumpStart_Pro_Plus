require "test_helper"

class ReceiptMailerTest < ActionMailer::TestCase
  test "emails the PDF receipt to the account's billing email" do
    account = accounts(:acme)
    charge = charge_with_fake_processor(account, amount: 4900, created_at: Time.zone.local(2026, 11, 2, 12), metadata: { "product" => SupportPack::PRODUCT })

    mail = ReceiptMailer.with(charge: charge).receipt

    assert_equal [ account.owner.email_address ], mail.to
    assert_equal "Your JumpStart Pro Plus receipt for $49.00", mail.subject
    assert_equal I18n.t("receipt_mailer.receipt.subject", business: Pay.business_name, amount: "$49.00"), mail.subject
    attachment = mail.attachments.sole
    assert_equal "receipt-2026-11-02-#{charge.id}.pdf", attachment.filename
    assert_equal "application/pdf", attachment.mime_type
    assert attachment.body.decoded.start_with?("%PDF-")

    text = mail.text_part.body.to_s
    assert_match account.name, text
    assert_match "Support pack", text
    assert_match "$49.00", text
    assert_match "ending in 1234", text
    assert_match "/accounts/#{account.id}/billing", text
  end
end
