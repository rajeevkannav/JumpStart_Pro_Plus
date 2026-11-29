require "test_helper"

class Accounts::SupportPacksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @acme = accounts(:acme)
  end

  test "the billing page offers the support pack to the owner" do
    enable_billing
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_select "section[aria-labelledby=support-pack-heading]" do
      assert_select "h2", "Support pack"
      assert_select "a[href=?]", new_account_support_pack_path(@acme), text: "Buy a support pack"
    end
  end

  test "buying starts embedded checkout in payment mode with the support pack price" do
    enable_billing
    sign_in_as @owner

    get new_account_support_pack_path(@acme)
    assert_response :success
    assert_select "h1", "Buy a support pack"

    started = fake_checkout.payments_started.sole
    assert_equal @acme, started[:account]
    assert_equal ENV[SupportPack::PRICE_ENV], started[:price_id]
    assert_equal SupportPack::PRODUCT, started[:product]
    assert_equal SupportPack::NAME, started[:description]
    assert_equal account_support_pack_url(@acme), started[:return_url]
    assert_empty fake_checkout.started, "no subscription checkout starts"

    assert_select "[data-controller=stripe-checkout][data-stripe-checkout-publishable-key-value=?]", Billing.public_key
    assert_select "[data-stripe-checkout-client-secret-value^=?]", started[:session_id]
    assert_includes csp_directive("script-src"), "https://js.stripe.com"
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "an account with a subscription can still buy a support pack" do
    enable_billing
    subscribe_with_fake_processor(@acme, "pro_monthly")
    sign_in_as @owner

    get new_account_support_pack_path(@acme)
    assert_response :success
  end

  test "returning from a paid checkout records the charge and offers its receipt" do
    enable_billing
    sign_in_as @owner
    get new_account_support_pack_path(@acme)

    get account_support_pack_path(@acme, stripe_checkout_session_id: fake_checkout.last_payment_session_id)
    assert_redirected_to account_billing_path(@acme)
    assert_match "support pack is paid", flash[:notice]

    charge = @acme.pay_charges.sole
    assert SupportPack.charge?(charge)
    follow_redirect!
    assert_select "section[aria-labelledby=receipts-heading] a[href=?]", account_billing_receipt_path(@acme, charge, format: :pdf)

    get account_billing_receipt_path(@acme, charge, format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
  end

  test "an unknown, reused or malformed session records nothing" do
    enable_billing
    sign_in_as @owner
    get new_account_support_pack_path(@acme)
    session_id = fake_checkout.last_payment_session_id
    get account_support_pack_path(@acme, stripe_checkout_session_id: session_id)
    assert_equal 1, @acme.pay_charges.count

    [ session_id, "cs_test_unknown", "../etc", "" ].each do |id|
      get account_support_pack_path(@acme, stripe_checkout_session_id: id)
      assert_redirected_to account_billing_path(@acme)
      assert_match "couldn't confirm", flash[:alert]
    end
    assert_equal 1, @acme.pay_charges.count
  end

  test "a subscription checkout session can't be redeemed as a support pack" do
    enable_billing
    sign_in_as @owner
    get new_account_checkout_path(@acme, plan: "pro_monthly")

    get account_support_pack_path(@acme, stripe_checkout_session_id: fake_checkout.last_session_id)
    assert_redirected_to account_billing_path(@acme)
    assert_empty @acme.pay_charges
  end

  test "a support pack session can't be redeemed as a subscription" do
    enable_billing
    sign_in_as @owner
    get new_account_support_pack_path(@acme)

    get account_checkout_path(@acme, stripe_checkout_session_id: fake_checkout.last_payment_session_id)
    assert_redirected_to account_billing_path(@acme)
    assert_nil @acme.reload.active_subscription
  end

  test "a Stripe error sends the owner back to billing" do
    enable_billing
    failing = Object.new
    failing.define_singleton_method(:start_payment) { |**| raise StripeCheckout::Error, "boom" }
    failing.define_singleton_method(:complete_payment) { |**| raise StripeCheckout::Error, "boom" }
    Billing.checkout = failing
    sign_in_as @owner

    get new_account_support_pack_path(@acme)
    assert_redirected_to account_billing_path(@acme)
    assert_match "Checkout couldn't start", flash[:alert]

    get account_support_pack_path(@acme, stripe_checkout_session_id: "cs_test_x")
    assert_redirected_to account_billing_path(@acme)
    assert_match "couldn't confirm", flash[:alert]
  end

  test "requires recent sudo" do
    enable_billing
    sign_in_as @owner
    Session.where(user: @owner).update_all(sudo_at: 1.hour.ago)
    path = new_account_support_pack_path(@acme)

    get path
    assert_redirected_to new_sudo_path(return_to: path)
    assert_empty fake_checkout.payments_started

    post sudo_path, params: { password: valid_password, return_to: path }
    assert_redirected_to path
  end

  # --- Hidden ----------------------------------------------------------------

  test "hidden and 404 when STRIPE_PRICE_SUPPORT_PACK is missing" do
    enable_billing(prices: %w[ STRIPE_PRICE_PRO_MONTHLY ])
    sign_in_as @owner

    get account_billing_path(@acme)
    assert_response :success
    assert_select "section[aria-labelledby=support-pack-heading]", count: 0
    assert_select "a[href=?]", new_account_support_pack_path(@acme), count: 0

    get new_account_support_pack_path(@acme)
    assert_response :not_found
    get account_support_pack_path(@acme, stripe_checkout_session_id: "cs_test_x")
    assert_response :not_found
    assert_empty fake_checkout.payments_started
  end

  test "404 with no Stripe env vars, even with a support pack price" do
    ENV[SupportPack::PRICE_ENV] = "price_#{SecureRandom.alphanumeric(14)}"
    sign_in_as @owner

    get new_account_support_pack_path(@acme)
    assert_response :not_found
    get account_support_pack_path(@acme)
    assert_response :not_found
  end

  test "404 with live Stripe keys" do
    use_live_stripe_keys
    ENV[SupportPack::PRICE_ENV] = "price_#{SecureRandom.alphanumeric(14)}"
    sign_in_as @owner

    get new_account_support_pack_path(@acme)
    assert_response :not_found
  end

  test "404 when billing is off, even when signed out" do
    get new_account_support_pack_path(@acme)
    assert_response :not_found
  end

  test "signed-out visitors are sent to sign in when billing is on" do
    enable_billing

    get new_account_support_pack_path(@acme)
    assert_redirected_to new_session_path
  end

  private
    def csp_directive(name)
      policy = response.headers["Content-Security-Policy"].to_s
      directive = policy.split(";").map(&:strip).find { |part| part.start_with?("#{name} ") }
      directive.to_s.split.drop(1)
    end
end
