require "test_helper"

class Accounts::BillingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @acme = accounts(:acme)
  end

  test "the owner sees free for an account without a subscription" do
    enable_billing
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :success
    assert_select "h1", "Billing"
    assert_current_plan "Free"
    assert_match "No subscription", response.body
    assert_match @owner.email_address, response.body
  end

  test "the owner sees the fake-processor plan and its renewal date" do
    enable_billing
    renews_at = 20.days.from_now
    subscribe_with_fake_processor(@acme, "pro_monthly", current_period_end: renews_at)
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :success
    assert_current_plan "Pro monthly"
    assert_match "$19 / month", response.body
    assert_match "Renews on #{renews_at.to_date.to_fs(:long)}", response.body
    assert_match "Your current plan", response.body
  end

  test "a cancelled subscription shows when it ends" do
    enable_billing
    ends_at = 9.days.from_now
    subscribe_with_fake_processor(@acme, "pro_yearly").update!(ends_at: ends_at)
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_current_plan "Pro yearly"
    assert_match "Ends on #{ends_at.to_date.to_fs(:long)}", response.body
  end

  test "the owner's personal account has a billing page too" do
    enable_billing
    sign_in_as @owner

    get account_billing_path(accounts(:one_personal))
    assert_response :success
    assert_current_plan "Free"
  end

  test "lists every plan on offer, each paid plan linking to its checkout" do
    enable_billing
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_select "h3", "Free"
    assert_select "h3", "Pro monthly"
    assert_select "h3", "Pro yearly"
    assert_select "a[href=?]", new_account_checkout_path(@acme, plan: "pro_monthly"), text: "Choose Pro monthly"
    assert_select "a[href=?]", new_account_checkout_path(@acme, plan: "pro_yearly"), text: "Choose Pro yearly"
  end

  test "a subscribed account gets no checkout links" do
    enable_billing
    subscribe_with_fake_processor(@acme, "pro_monthly")
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_select "a", text: /Choose Pro/, count: 0
    assert_match "Already subscribed", response.body
  end

  test "a plan whose price env var is missing is hidden instead of failing" do
    enable_billing(prices: %w[ STRIPE_PRICE_PRO_YEARLY ])
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :success
    assert_select "h3", "Pro yearly"
    assert_select "h3", text: "Pro monthly", count: 0
  end

  test "with no paid prices set only free is offered" do
    enable_billing(prices: [])
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :success
    assert_select "h3", "Free"
    assert_select "h3", text: /Pro/, count: 0
  end

  test "404 with no Stripe env vars" do
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :not_found
  end

  test "404 with live Stripe keys" do
    use_live_stripe_keys
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :not_found
  end

  test "404 when billing is off, even when signed out" do
    get account_billing_path(@acme)
    assert_response :not_found
  end

  test "signed-out visitors are sent to sign in when billing is on" do
    enable_billing

    get account_billing_path(@acme)
    assert_redirected_to new_session_path
  end

  private
    def assert_current_plan(name)
      assert_select "section[aria-labelledby=current-plan-heading]", text: /#{Regexp.escape(name)}/
    end
end
