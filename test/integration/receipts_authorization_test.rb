require "test_helper"

# Receipts and the support pack are the account owner's alone. Admins,
# members, former owners and other tenants get a 404 (never 403), and
# nothing of account A is reachable from account B.
class ReceiptsAuthorizationTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @acme = accounts(:acme)
    @globex = accounts(:globex)
    @admin = User.create!(email_address: "receipts-admin@example.com", password: valid_password)
    @member = User.create!(email_address: "receipts-member@example.com", password: valid_password)
    @acme.account_users.create!(user: @admin, role: "admin")
    @acme.account_users.create!(user: @member, role: "member")
  end

  def sign_in_to_acme(user)
    sign_in_as user
    post account_switch_path(@acme)
  end

  # --- Receipts ---------------------------------------------------------

  test "the owner can download the account's receipt" do
    enable_billing
    charge = charge_with_fake_processor(@acme)
    sign_in_to_acme @owner

    get account_billing_receipt_path(@acme, charge, format: :pdf)
    assert_response :success
  end

  test "admins and members get 404 for the account's receipts and see no receipt links" do
    enable_billing
    charge = charge_with_fake_processor(@acme)

    [ @admin, @member ].each do |user|
      sign_in_to_acme user
      get account_billing_receipt_path(@acme, charge, format: :pdf)
      assert_response :not_found, "#{user.email_address} should not download receipts"

      get account_path(@acme)
      assert_select "a[href=?]", account_billing_receipt_path(@acme, charge, format: :pdf), count: 0
      delete session_path
    end
  end

  test "a former owner gets 404 for receipts after transferring ownership" do
    enable_billing
    charge = charge_with_fake_processor(@acme)
    @acme.transfer_ownership_to!(@admin)
    sign_in_to_acme @owner

    get account_billing_receipt_path(@acme, charge, format: :pdf)
    assert_response :not_found
  end

  test "the new owner can download receipts after a transfer" do
    enable_billing
    charge = charge_with_fake_processor(@acme)
    @acme.transfer_ownership_to!(@admin)
    sign_in_to_acme @admin

    get account_billing_receipt_path(@acme, charge, format: :pdf)
    assert_response :success
  end

  test "account A's receipts are a 404 for account B's owner" do
    enable_billing
    acme_charge = charge_with_fake_processor(@acme)
    sign_in_as users(:two)

    get account_billing_receipt_path(@acme, acme_charge, format: :pdf)
    assert_response :not_found
    # Not through B's own account either.
    get account_billing_receipt_path(@globex, acme_charge, format: :pdf)
    assert_response :not_found
  end

  test "a receipt of one of your accounts can't be fetched through your other account" do
    enable_billing
    acme_charge = charge_with_fake_processor(@acme)
    globex_charge = charge_with_fake_processor(@globex)
    sign_in_as @owner

    get account_billing_receipt_path(accounts(:one_personal), acme_charge, format: :pdf)
    assert_response :not_found
    get account_billing_receipt_path(@acme, globex_charge, format: :pdf)
    assert_response :not_found
    get account_billing_receipt_path(@globex, globex_charge, format: :pdf)
    assert_response :not_found
  end

  test "another tenant's receipts never show on your billing page" do
    enable_billing
    globex_charge = charge_with_fake_processor(@globex, amount: 77_700)
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :success
    assert_select "a[href=?]", account_billing_receipt_path(@globex, globex_charge, format: :pdf), count: 0
    assert_select "section[aria-labelledby=receipts-heading]", text: /No receipts yet/
    assert_no_match "$777", response.body
  end

  # --- Support pack -------------------------------------------------------

  test "the owner can buy a support pack and return from checkout" do
    enable_billing
    sign_in_to_acme @owner

    get new_account_support_pack_path(@acme)
    assert_response :success
    get account_support_pack_path(@acme, stripe_checkout_session_id: fake_checkout.last_payment_session_id)
    assert_redirected_to account_billing_path(@acme)
    assert_equal 1, @acme.pay_charges.count
  end

  test "admins and members get 404 from the support pack, before any sudo prompt" do
    enable_billing
    sign_in_to_acme @owner
    get new_account_support_pack_path(@acme)
    session_id = fake_checkout.last_payment_session_id
    delete session_path

    [ @admin, @member ].each do |user|
      sign_in_to_acme user
      Session.where(user: user).update_all(sudo_at: 1.hour.ago)

      get new_account_support_pack_path(@acme)
      assert_response :not_found, "#{user.email_address} should not start a support pack checkout"
      get account_support_pack_path(@acme, stripe_checkout_session_id: session_id)
      assert_response :not_found, "#{user.email_address} should not complete it"

      get account_path(@acme)
      assert_select "a[href=?]", new_account_support_pack_path(@acme), count: 0
      delete session_path
    end
    assert_equal 1, fake_checkout.payments_started.size
    assert_empty @acme.pay_charges
  end

  test "a former owner gets 404 from the support pack after transferring ownership" do
    enable_billing
    @acme.transfer_ownership_to!(@admin)
    sign_in_to_acme @owner

    get new_account_support_pack_path(@acme)
    assert_response :not_found
  end

  test "nobody can buy a support pack for another tenant or redeem its session" do
    enable_billing
    sign_in_as users(:two)
    get new_account_support_pack_path(@globex)
    globex_session = fake_checkout.last_payment_session_id
    delete session_path

    sign_in_as @owner
    [ @globex, accounts(:two_personal) ].each do |account|
      get new_account_support_pack_path(account)
      assert_response :not_found
      get account_support_pack_path(account, stripe_checkout_session_id: globex_session)
      assert_response :not_found
    end
    get new_account_support_pack_path(account_id: Account.maximum(:id).to_i + 1)
    assert_response :not_found

    # Globex's session can't be redeemed on one of your own accounts either.
    get account_support_pack_path(@acme, stripe_checkout_session_id: globex_session)
    assert_redirected_to account_billing_path(@acme)
    assert_empty @acme.pay_charges
    assert_empty @globex.pay_charges
  end

  # --- Billing off ----------------------------------------------------------

  test "with no Stripe env vars or with live keys every new route is a 404 and no links show" do
    charge = charge_with_fake_processor(@acme)
    sign_in_to_acme @owner

    [ false, true ].each do |live_keys|
      use_live_stripe_keys if live_keys
      ENV[SupportPack::PRICE_ENV] = "price_#{SecureRandom.alphanumeric(14)}"

      get account_billing_receipt_path(@acme, charge, format: :pdf)
      assert_response :not_found
      get new_account_support_pack_path(@acme)
      assert_response :not_found
      get account_support_pack_path(@acme)
      assert_response :not_found

      get account_path(@acme)
      assert_response :success
      assert_select "a", text: "Billing", count: 0
      assert_select "a[href=?]", new_account_support_pack_path(@acme), count: 0
    end
  end
end
