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

  test "a subscription cancelled at period end shows when it cancels" do
    enable_billing
    ends_at = 9.days.from_now
    subscribe_with_fake_processor(@acme, "pro_yearly").update!(ends_at: ends_at)
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_current_plan "Pro yearly"
    assert_select "section[aria-labelledby=current-plan-heading]", text: /Cancels on #{Regexp.escape(ends_at.to_date.to_fs(:long))}/
  end

  # --- Billing portal button ---------------------------------------------

  test "the owner gets a button to Stripe's billing portal" do
    enable_billing
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_select "form[action=?][method=post]", account_billing_portal_path(@acme) do
      assert_select "button", "Open billing portal"
    end
  end

  # --- Invoices ----------------------------------------------------------

  test "with no charges the invoices section says so" do
    enable_billing
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_select "h2", "Invoices"
    assert_match "No invoices yet.", response.body
  end

  test "lists the account's charges newest first with date, amount, status and invoice link" do
    enable_billing
    url = hosted_invoice_url
    charge_with_fake_processor(@acme, amount: 1900, created_at: Time.zone.local(2026, 9, 3), invoice_url: url)
    charge_with_fake_processor(@acme, amount: 19050, created_at: Time.zone.local(2026, 10, 3))
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :success
    rows = css_select("section[aria-labelledby=invoices-heading] li").map { |li| li.text.squish }
    assert_equal 2, rows.size
    assert_match(/Date #{long_date(2026, 10, 3)} Amount \$190\.50 Status Paid Invoice No invoice/, rows.first)
    assert_match(/Date #{long_date(2026, 9, 3)} Amount \$19 Status Paid Invoice View invoice/, rows.second)

    assert_select "section[aria-labelledby=invoices-heading] a[href=?]", url do |links|
      assert_equal "_blank", links.first["target"]
      assert_equal "noopener noreferrer", links.first["rel"]
    end
  end

  test "refunded, partially refunded and failed charges show their status" do
    enable_billing
    charge_with_fake_processor(@acme, amount: 1900, amount_refunded: 1900, created_at: 3.days.ago)
    charge_with_fake_processor(@acme, amount: 1900, amount_refunded: 500, created_at: 2.days.ago)
    charge_with_fake_processor(@acme, amount: 1900, object: { "status" => "failed" }, created_at: 1.day.ago)
    sign_in_as @owner

    get account_billing_path(@acme)
    statuses = css_select("section[aria-labelledby=invoices-heading] li").map { |li| li.text.squish }
    assert_match "Failed", statuses[0]
    assert_match "Partially refunded", statuses[1]
    assert_match(/Status Refunded/, statuses[2])
  end

  test "an invoice URL that isn't Stripe's is never linked" do
    enable_billing
    [ "javascript:alert(1)", "http://invoice.stripe.com/i/x", "https://evil.example/i/x", "https://stripe.com.evil.example/x" ].each do |url|
      charge_with_fake_processor(@acme, invoice_url: url)
    end
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_select "section[aria-labelledby=invoices-heading] a", count: 0
    assert_match "No invoice", response.body
    assert_no_match "evil.example", response.body
    assert_no_match "javascript:", response.body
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
    def long_date(year, month, day)
      Regexp.escape(Date.new(year, month, day).to_fs(:long))
    end

    def assert_current_plan(name)
      assert_select "section[aria-labelledby=current-plan-heading]", text: /#{Regexp.escape(name)}/
    end
end
