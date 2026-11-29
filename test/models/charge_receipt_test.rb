require "test_helper"

class ChargeReceiptTest < ActiveSupport::TestCase
  include ResendTestHelper
  setup do
    @acme = accounts(:acme)
    ActionMailer::Base.deliveries.clear
  end

  test "a paid charge has a receipt; failed, pending and zero charges don't" do
    assert ChargeReceipt.available?(charge_with_fake_processor(@acme))
    assert ChargeReceipt.available?(charge_with_fake_processor(@acme, object: { "status" => "succeeded" }))
    assert_not ChargeReceipt.available?(charge_with_fake_processor(@acme, object: { "status" => "failed" }))
    assert_not ChargeReceipt.available?(charge_with_fake_processor(@acme, object: { "status" => "pending" }))
    assert_not ChargeReceipt.available?(charge_with_fake_processor(@acme, amount: 0))
  end

  test "shows the account name, billing email, amount, date and description" do
    charge = charge_with_fake_processor(@acme, amount: 4900, created_at: Time.zone.local(2026, 11, 2, 12), metadata: { "product" => SupportPack::PRODUCT })
    receipt = ChargeReceipt.new(charge)

    assert_equal [ @acme.name, @acme.owner.email_address ], receipt.recipient
    assert_equal "$49.00", receipt.amount
    assert_equal Date.new(2026, 11, 2).to_fs(:long), receipt.date
    assert_equal "Support pack", receipt.description
    assert_includes receipt.line_items, [ "Support pack", "$49.00" ]
    assert_includes receipt.line_items, [ "Amount paid", "$49.00" ]
    assert_equal "receipt-2026-11-02-#{charge.id}.pdf", receipt.filename
  end

  test "a support pack charge is recognised by its Stripe description too" do
    charge = charge_with_fake_processor(@acme, object: { "status" => "succeeded", "description" => SupportPack::NAME })

    assert_equal "Support pack", ChargeReceipt.new(charge).description
  end

  test "a subscription charge names its plan" do
    enable_billing
    subscription = subscribe_with_fake_processor(@acme, "pro_monthly")
    charge = charge_with_fake_processor(@acme, subscription_id: subscription.id)

    assert_equal "Pro monthly subscription", ChargeReceipt.new(charge).description
  end

  test "any other charge is a generic payment" do
    assert_equal "Payment to JumpStart Pro Plus", ChargeReceipt.new(charge_with_fake_processor(@acme)).description
  end

  test "only the card's last 4 digits are shown" do
    charge = charge_with_fake_processor(@acme)
    charge.update!(brand: "visa", last4: "4242424242424242")
    receipt = ChargeReceipt.new(charge)

    assert_equal "Visa ending in 4242", receipt.payment_method
    assert_equal [ "Payment method", "Visa ending in 4242" ], receipt.details.last
    assert_not_includes receipt.details.flatten.join(" "), "424242424242"
  end

  test "a refund is listed on the receipt" do
    receipt = ChargeReceipt.new(charge_with_fake_processor(@acme, amount: 1900, amount_refunded: 500))

    assert_includes receipt.line_items, [ "Refunded", "$5.00" ]
  end

  test "renders a PDF" do
    pdf = ChargeReceipt.new(charge_with_fake_processor(@acme)).render

    assert pdf.start_with?("%PDF-")
  end

  test "markup in an account name is printed as text, not formatting" do
    @acme.update!(name: "<link href='https://evil.example'>Acme</link> & Co")

    pdf = ChargeReceipt.new(charge_with_fake_processor(@acme)).render
    assert pdf.start_with?("%PDF-")
    assert_not_includes pdf, "/URI (https://evil.example)"
  end

  test "email_once sends the receipt to the billing email once" do
    charge = charge_with_fake_processor(@acme)

    assert ChargeReceipt.new(charge).email_once
    assert_not ChargeReceipt.new(charge.reload).email_once
    assert_not ChargeReceipt.new(charge).email_once

    mail = ActionMailer::Base.deliveries.sole
    assert_equal [ @acme.owner.email_address ], mail.to
    assert_equal [ ChargeReceipt.new(charge).filename ], mail.attachments.map(&:filename)
    assert charge.reload.receipt_emailed_at
  end

  test "email_once sends nothing for a failed charge" do
    charge = charge_with_fake_processor(@acme, object: { "status" => "failed" })

    assert_not ChargeReceipt.new(charge).email_once
    assert_empty ActionMailer::Base.deliveries
    assert_nil charge.reload.receipt_emailed_at
  end

  test "email_once posts the receipt PDF to Resend, and a Resend failure leaves it to be retried" do
    charge = charge_with_fake_processor(@acme)
    failing = ResendTestHelper::RecordingTransport.new(status: 503, body: "unavailable")
    working = ResendTestHelper::RecordingTransport.new
    key = fake_resend_api_key

    with_resend_delivery(api_key: key, transport: failing, logger: nil) do
      assert_raises(ResendDelivery::Error) { ChargeReceipt.new(charge).email_once }
    end
    assert_nil charge.reload.receipt_emailed_at

    with_resend_delivery(api_key: key, transport: working, logger: nil) do
      assert ChargeReceipt.new(charge).email_once
    end
    json = working.requests.sole.json
    assert_equal [ @acme.owner.email_address ], json["to"]
    assert_equal [ ChargeReceipt.new(charge).filename ], json["attachments"].map { |a| a["filename"] }
    assert charge.reload.receipt_emailed_at
  end
end
