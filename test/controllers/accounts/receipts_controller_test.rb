require "test_helper"

class Accounts::ReceiptsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @acme = accounts(:acme)
  end

  test "the owner downloads a charge's receipt as a PDF" do
    enable_billing
    charge = charge_with_fake_processor(@acme, amount: 4900, created_at: Time.zone.local(2026, 11, 2, 12))
    sign_in_as @owner

    get account_billing_receipt_path(@acme, charge, format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_match "attachment", response.headers["Content-Disposition"]
    assert_match "receipt-2026-11-02-#{charge.id}.pdf", response.headers["Content-Disposition"]
    assert_match "no-store", response.headers["Cache-Control"]
    assert response.body.start_with?("%PDF-")
  end

  test "the billing page links each paid charge to its receipt" do
    enable_billing
    paid = charge_with_fake_processor(@acme, metadata: { "product" => SupportPack::PRODUCT })
    failed = charge_with_fake_processor(@acme, object: { "status" => "failed" })
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_select "section[aria-labelledby=receipts-heading]" do
      assert_select "a[href=?]", account_billing_receipt_path(@acme, paid, format: :pdf), text: /Download receipt/
      assert_select "a[href=?]", account_billing_receipt_path(@acme, failed, format: :pdf), count: 0
      assert_select "li", text: /Support pack/
    end
  end

  test "with no paid charges the receipts section says so" do
    enable_billing
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_select "section[aria-labelledby=receipts-heading]", text: /No receipts yet/
  end

  test "a failed charge has no receipt" do
    enable_billing
    charge = charge_with_fake_processor(@acme, object: { "status" => "failed" })
    sign_in_as @owner

    get account_billing_receipt_path(@acme, charge, format: :pdf)
    assert_response :not_found
  end

  test "an unknown charge is a 404" do
    enable_billing
    sign_in_as @owner

    get account_billing_receipt_path(@acme, id: Pay::Charge.maximum(:id).to_i + 1, format: :pdf)
    assert_response :not_found
  end

  test "only the PDF format is routed" do
    enable_billing
    charge = charge_with_fake_processor(@acme)
    sign_in_as @owner

    get "/accounts/#{@acme.id}/billing/receipts/#{charge.id}"
    assert_response :not_found
    get "/accounts/#{@acme.id}/billing/receipts/#{charge.id}.html"
    assert_response :not_found
  end

  test "404 with no Stripe env vars" do
    charge = charge_with_fake_processor(@acme)
    sign_in_as @owner

    get account_billing_receipt_path(@acme, charge, format: :pdf)
    assert_response :not_found
  end

  test "404 with live Stripe keys" do
    use_live_stripe_keys
    charge = charge_with_fake_processor(@acme)
    sign_in_as @owner

    get account_billing_receipt_path(@acme, charge, format: :pdf)
    assert_response :not_found
  end

  test "signed-out visitors are sent to sign in when billing is on" do
    enable_billing
    charge = charge_with_fake_processor(@acme)

    get account_billing_receipt_path(@acme, charge, format: :pdf)
    assert_redirected_to new_session_path
  end
end
