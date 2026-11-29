require "test_helper"

# Billing is the account owner's alone. Admins, members and other tenants get
# a 404 (never 403), and billing links only show to the owner while billing
# is enabled.
class BillingAuthorizationTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @acme = accounts(:acme)
    @admin = User.create!(email_address: "billing-admin@example.com", password: valid_password)
    @member = User.create!(email_address: "billing-member@example.com", password: valid_password)
    @acme.account_users.create!(user: @admin, role: "admin")
    @acme.account_users.create!(user: @member, role: "member")
  end

  def sign_in_to_acme(user)
    sign_in_as user
    post account_switch_path(@acme)
  end

  test "the owner can open billing" do
    enable_billing
    sign_in_to_acme @owner

    get account_billing_path(@acme)
    assert_response :success
  end

  test "admins and members get 404" do
    enable_billing

    [ @admin, @member ].each do |user|
      sign_in_to_acme user
      get account_billing_path(@acme)
      assert_response :not_found, "#{user.email_address} should not see billing"
      delete session_path
    end
  end

  test "a former owner gets 404 after transferring ownership" do
    enable_billing
    @acme.transfer_ownership_to!(@admin)
    sign_in_to_acme @owner

    get account_billing_path(@acme)
    assert_response :not_found
  end

  test "the new owner can open billing after a transfer" do
    enable_billing
    @acme.transfer_ownership_to!(@admin)
    sign_in_to_acme @admin

    get account_billing_path(@acme)
    assert_response :success
  end

  # --- Cross-tenant isolation ----------------------------------------------

  test "nobody can reach another tenant's billing" do
    enable_billing
    subscribe_with_fake_processor(accounts(:globex), "pro_yearly")
    sign_in_as @owner

    [ accounts(:globex), accounts(:two_personal) ].each do |account|
      get account_billing_path(account)
      assert_response :not_found
    end
  end

  test "an unknown account id is a 404 too" do
    enable_billing
    sign_in_as @owner

    get account_billing_path(account_id: Account.maximum(:id).to_i + 1)
    assert_response :not_found
  end

  test "another tenant's subscription never shows on your billing page" do
    enable_billing
    subscribe_with_fake_processor(accounts(:globex), "pro_yearly")
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :success
    assert_select "section[aria-labelledby=current-plan-heading]", text: /Free/
    assert_select "section[aria-labelledby=current-plan-heading]", text: /Pro yearly/, count: 0
  end

  # --- Checkout -------------------------------------------------------------

  test "the owner can start checkout and return from it" do
    enable_billing
    sign_in_to_acme @owner

    get new_account_checkout_path(@acme, plan: "pro_monthly")
    assert_response :success
    get account_checkout_path(@acme, stripe_checkout_session_id: fake_checkout.last_session_id)
    assert_redirected_to account_billing_path(@acme)
    assert @acme.reload.active_subscription
  end

  test "admins and members get 404 from checkout, before any sudo prompt" do
    enable_billing
    sign_in_to_acme @owner
    get new_account_checkout_path(@acme, plan: "pro_monthly")
    session_id = fake_checkout.last_session_id
    delete session_path

    [ @admin, @member ].each do |user|
      sign_in_to_acme user
      Session.where(user: user).update_all(sudo_at: 1.hour.ago)

      get new_account_checkout_path(@acme, plan: "pro_monthly")
      assert_response :not_found, "#{user.email_address} should not start checkout"
      get account_checkout_path(@acme, stripe_checkout_session_id: session_id)
      assert_response :not_found, "#{user.email_address} should not complete checkout"
      delete session_path
    end
    assert_equal 1, fake_checkout.started.size
    assert_nil @acme.reload.active_subscription
  end

  test "a former owner gets 404 from checkout after transferring ownership" do
    enable_billing
    @acme.transfer_ownership_to!(@admin)
    sign_in_to_acme @owner

    get new_account_checkout_path(@acme, plan: "pro_monthly")
    assert_response :not_found
  end

  test "nobody can check out for another tenant" do
    enable_billing
    sign_in_as users(:two)
    get new_account_checkout_path(accounts(:globex), plan: "pro_monthly")
    globex_session = fake_checkout.last_session_id
    delete session_path

    sign_in_as @owner
    [ accounts(:globex), accounts(:two_personal) ].each do |account|
      get new_account_checkout_path(account, plan: "pro_monthly")
      assert_response :not_found
      get account_checkout_path(account, stripe_checkout_session_id: globex_session)
      assert_response :not_found
    end
    get new_account_checkout_path(account_id: Account.maximum(:id).to_i + 1, plan: "pro_monthly")
    assert_response :not_found

    # Globex's session can't be redeemed on one of your own accounts either.
    get account_checkout_path(@acme, stripe_checkout_session_id: globex_session)
    assert_redirected_to account_billing_path(@acme)
    assert_nil @acme.reload.active_subscription
    assert_nil accounts(:globex).reload.active_subscription
  end

  test "admins and members see no checkout links" do
    enable_billing

    [ @admin, @member ].each do |user|
      sign_in_to_acme user
      get account_path(@acme)
      assert_select "a[href^=?]", new_account_checkout_path(@acme), count: 0
      delete session_path
    end
  end

  # --- Billing portal ---------------------------------------------------

  test "the owner can open the billing portal" do
    enable_billing
    sign_in_to_acme @owner

    post account_billing_portal_path(@acme)
    assert_redirected_to fake_portal.opened.sole[:url]
  end

  test "admins and members get 404 from the billing portal, before any sudo prompt" do
    enable_billing

    [ @admin, @member ].each do |user|
      sign_in_to_acme user
      post account_billing_portal_path(@acme)
      assert_response :not_found, "#{user.email_address} should not open the portal"

      Session.where(user: user).update_all(sudo_at: 1.hour.ago)
      post account_billing_portal_path(@acme)
      assert_response :not_found, "#{user.email_address} should get 404, not a sudo prompt"
      delete session_path
    end
    assert_empty fake_portal.opened
  end

  test "a former owner gets 404 from the billing portal after transferring ownership" do
    enable_billing
    @acme.transfer_ownership_to!(@admin)
    sign_in_to_acme @owner

    post account_billing_portal_path(@acme)
    assert_response :not_found
    assert_empty fake_portal.opened
  end

  test "nobody can open another tenant's billing portal" do
    enable_billing
    sign_in_as @owner

    [ accounts(:globex), accounts(:two_personal) ].each do |account|
      post account_billing_portal_path(account)
      assert_response :not_found
    end
    post account_billing_portal_path(account_id: Account.maximum(:id).to_i + 1)
    assert_response :not_found
    assert_empty fake_portal.opened
  end

  test "admins and members see no billing portal button" do
    enable_billing

    [ @admin, @member ].each do |user|
      sign_in_to_acme user
      get account_path(@acme)
      assert_select "form[action=?]", account_billing_portal_path(@acme), count: 0
      delete session_path
    end
  end

  # --- Invoices ---------------------------------------------------------

  test "another tenant's invoices never show on your billing page" do
    enable_billing
    globex_url = hosted_invoice_url
    charge_with_fake_processor(accounts(:globex), amount: 77_700, invoice_url: globex_url)
    charge_with_fake_processor(@acme, amount: 1900)
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :success
    assert_match "$19", response.body
    assert_no_match "$777", response.body
    assert_no_match globex_url, response.body

    get account_billing_path(accounts(:globex))
    assert_response :not_found
  end

  test "invoices of one of your accounts don't show on your other account" do
    enable_billing
    charge_with_fake_processor(@acme, amount: 4_200)
    sign_in_as @owner

    get account_billing_path(accounts(:one_personal))
    assert_response :success
    assert_no_match "$42", response.body
    assert_match "No invoices yet.", response.body
  end

  # --- Links ---------------------------------------------------------------

  test "the owner sees billing links while billing is enabled" do
    enable_billing
    sign_in_to_acme @owner

    get account_path(@acme)
    assert_select "a[href=?]", account_billing_path(@acme), minimum: 1
  end

  test "admins and members see no billing links" do
    enable_billing

    [ @admin, @member ].each do |user|
      sign_in_to_acme user
      get account_path(@acme)
      assert_response :success
      assert_select "a[href=?]", account_billing_path(@acme), count: 0
      assert_select "a", text: "Billing", count: 0
      delete session_path
    end
  end

  test "no billing links with no Stripe env vars" do
    sign_in_to_acme @owner

    get account_path(@acme)
    assert_response :success
    assert_select "a", text: "Billing", count: 0
  end

  test "no billing links with live Stripe keys" do
    use_live_stripe_keys
    sign_in_to_acme @owner

    get account_path(@acme)
    assert_response :success
    assert_select "a", text: "Billing", count: 0
  end
end
