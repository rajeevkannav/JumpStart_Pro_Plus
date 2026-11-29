require "test_helper"

class Accounts::CheckoutsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @acme = accounts(:acme)
  end

  # --- Starting checkout ---------------------------------------------------

  test "choosing a plan starts embedded checkout for that plan's price" do
    enable_billing
    sign_in_as @owner

    get new_account_checkout_path(@acme, plan: "pro_monthly")
    assert_response :success
    assert_select "h1", "Subscribe to Pro monthly"

    started = fake_checkout.started.sole
    assert_equal @acme, started[:account]
    assert_equal Plan.find("pro_monthly").price_id, started[:plan].price_id
    assert_equal account_checkout_url(@acme), started[:return_url]

    assert_select "[data-controller=stripe-checkout][data-stripe-checkout-publishable-key-value=?]", Billing.public_key
    assert_select "[data-stripe-checkout-client-secret-value^=?]", started[:session_id]
    assert_select "[data-stripe-checkout-script-url-value=?]", Billing::STRIPE_JS_URL
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "the yearly plan checks out with the yearly price" do
    enable_billing
    sign_in_as @owner

    get new_account_checkout_path(@acme, plan: "pro_yearly")
    assert_response :success
    assert_equal ENV["STRIPE_PRICE_PRO_YEARLY"], fake_checkout.started.sole[:plan].price_id
  end

  test "unknown, free and unpriced plans are a 404 and start nothing" do
    enable_billing(prices: %w[ STRIPE_PRICE_PRO_YEARLY ])
    sign_in_as @owner

    [ "enterprise", "free", "pro_monthly", "", "unlisted" ].each do |plan|
      get new_account_checkout_path(@acme, plan: plan)
      assert_response :not_found, "plan #{plan.inspect} should 404"
    end
    get new_account_checkout_path(@acme)
    assert_response :not_found
    assert_empty fake_checkout.started
  end

  test "the checkout page allows Stripe.js and nothing else from outside" do
    enable_billing
    sign_in_as @owner

    get new_account_checkout_path(@acme, plan: "pro_monthly")
    script_src = csp_directive("script-src")
    assert_includes script_src, "'self'"
    assert_includes script_src, "https://js.stripe.com"
    assert_equal [ "'self'", "https://js.stripe.com" ], script_src.reject { |source| source.start_with?("'nonce-") }
    assert_includes csp_directive("frame-src"), "https://js.stripe.com"
  end

  test "other pages don't allow Stripe.js" do
    enable_billing
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_not_includes csp_directive("script-src"), "https://js.stripe.com"
  end

  test "a Stripe error sends the owner back to billing" do
    enable_billing
    failing = Object.new
    failing.define_singleton_method(:start) { |**| raise StripeCheckout::Error, "boom" }
    Billing.checkout = failing
    sign_in_as @owner

    get new_account_checkout_path(@acme, plan: "pro_monthly")
    assert_redirected_to account_billing_path(@acme)
    assert_equal "Checkout couldn't start. Please try again.", flash[:alert]
  end

  # --- Returning from checkout ----------------------------------------------

  test "returning from checkout records the subscription and shows the new plan" do
    enable_billing
    sign_in_as @owner
    get new_account_checkout_path(@acme, plan: "pro_monthly")

    get account_checkout_path(@acme, stripe_checkout_session_id: fake_checkout.last_session_id)
    assert_redirected_to account_billing_path(@acme)
    assert_equal "Thanks! Acme is now on the Pro monthly plan.", flash[:notice]
    assert_equal Plan.find("pro_monthly"), @acme.reload.current_plan

    follow_redirect!
    assert_select "section[aria-labelledby=current-plan-heading]", text: /Pro monthly/
  end

  test "returning with an unknown or missing session records nothing" do
    enable_billing
    sign_in_as @owner

    [ "cs_test_unknown", "", "bad id/../x" ].each do |session_id|
      get account_checkout_path(@acme, stripe_checkout_session_id: session_id)
      assert_redirected_to account_billing_path(@acme)
      assert_match "couldn't confirm", flash[:alert]
    end
    get account_checkout_path(@acme)
    assert_redirected_to account_billing_path(@acme)
    assert_nil @acme.reload.active_subscription
  end

  test "a session started for one account can't subscribe another" do
    enable_billing
    sign_in_as @owner
    get new_account_checkout_path(@acme, plan: "pro_monthly")
    session_id = fake_checkout.last_session_id
    personal = accounts(:one_personal)

    get account_checkout_path(personal, stripe_checkout_session_id: session_id)
    assert_redirected_to account_billing_path(personal)
    assert_nil personal.reload.active_subscription
    assert_nil @acme.reload.active_subscription
  end

  # --- One subscription per account ---------------------------------------

  test "an account with an active subscription can't start a second one" do
    enable_billing
    subscribe_with_fake_processor(@acme, "pro_monthly")
    sign_in_as @owner

    get new_account_checkout_path(@acme, plan: "pro_yearly")
    assert_redirected_to account_billing_path(@acme)
    assert_equal "Acme already has a subscription. An account can only have one.", flash[:notice]
    assert_empty fake_checkout.started
    assert_equal 1, @acme.pay_subscriptions.count
  end

  test "another of the owner's accounts can still subscribe" do
    enable_billing
    subscribe_with_fake_processor(@acme, "pro_monthly")
    sign_in_as @owner

    get new_account_checkout_path(accounts(:one_personal), plan: "pro_yearly")
    assert_response :success
  end

  # --- Sudo ----------------------------------------------------------------

  test "requires recent sudo" do
    enable_billing
    sign_in_as @owner
    Session.where(user: @owner).update_all(sudo_at: 1.hour.ago)
    path = new_account_checkout_path(@acme, plan: "pro_monthly")

    get path
    assert_redirected_to new_sudo_path(return_to: path)
    assert_empty fake_checkout.started

    post sudo_path, params: { password: valid_password, return_to: path }
    assert_redirected_to path
  end

  # --- Billing off ---------------------------------------------------------

  test "404 with no Stripe env vars" do
    sign_in_as @owner

    get new_account_checkout_path(@acme, plan: "pro_monthly")
    assert_response :not_found
    get account_checkout_path(@acme, stripe_checkout_session_id: "cs_test_x")
    assert_response :not_found
  end

  test "404 with live Stripe keys" do
    use_live_stripe_keys
    ENV["STRIPE_PRICE_PRO_MONTHLY"] = "price_#{SecureRandom.alphanumeric(14)}"
    sign_in_as @owner

    get new_account_checkout_path(@acme, plan: "pro_monthly")
    assert_response :not_found
    get account_checkout_path(@acme, stripe_checkout_session_id: "cs_test_x")
    assert_response :not_found
    assert_empty fake_checkout.started
  end

  test "signed-out visitors are sent to sign in when billing is on" do
    enable_billing

    get new_account_checkout_path(@acme, plan: "pro_monthly")
    assert_redirected_to new_session_path
    get account_checkout_path(@acme)
    assert_redirected_to new_session_path
  end

  private
    def csp_directive(name)
      policy = response.headers["Content-Security-Policy"].to_s
      directive = policy.split(";").map(&:strip).find { |part| part.start_with?("#{name} ") }
      directive.to_s.split.drop(1)
    end
end
