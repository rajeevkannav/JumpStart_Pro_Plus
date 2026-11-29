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
