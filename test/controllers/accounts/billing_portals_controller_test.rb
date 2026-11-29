require "test_helper"

class Accounts::BillingPortalsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @acme = accounts(:acme)
  end

  test "the owner is sent to a billing portal session that returns to billing" do
    enable_billing
    sign_in_as @owner

    post account_billing_portal_path(@acme)
    opened = fake_portal.opened.sole
    assert_redirected_to opened[:url]
    assert_response :see_other
    assert_equal @acme, opened[:account]
    assert_equal account_billing_url(@acme), opened[:return_url]
  end

  test "works for the owner's personal account too" do
    enable_billing
    sign_in_as @owner

    post account_billing_portal_path(accounts(:one_personal))
    assert_equal accounts(:one_personal), fake_portal.opened.sole[:account]
  end

  test "a Stripe error sends the owner back to billing" do
    enable_billing
    failing = Object.new
    failing.define_singleton_method(:url_for) { |**| raise StripeBillingPortal::Error, "boom" }
    Billing.portal = failing
    sign_in_as @owner

    post account_billing_portal_path(@acme)
    assert_redirected_to account_billing_path(@acme)
    assert_equal "The billing portal couldn't open. Please try again.", flash[:alert]
  end

  test "requires recent sudo and comes back to the billing page" do
    enable_billing
    sign_in_as @owner
    Session.where(user: @owner).update_all(sudo_at: 1.hour.ago)

    post account_billing_portal_path(@acme)
    assert_redirected_to new_sudo_path(return_to: account_billing_path(@acme))
    assert_empty fake_portal.opened

    post sudo_path, params: { password: valid_password, return_to: account_billing_path(@acme) }
    assert_redirected_to account_billing_path(@acme)
    post account_billing_portal_path(@acme)
    assert_equal 1, fake_portal.opened.size
  end

  test "404 with no Stripe env vars" do
    sign_in_as @owner

    post account_billing_portal_path(@acme)
    assert_response :not_found
    assert_empty fake_portal.opened
  end

  test "404 with live Stripe keys" do
    use_live_stripe_keys
    sign_in_as @owner

    post account_billing_portal_path(@acme)
    assert_response :not_found
    assert_empty fake_portal.opened
  end

  test "signed-out visitors are sent to sign in when billing is on" do
    enable_billing

    post account_billing_portal_path(@acme)
    assert_redirected_to new_session_path
    assert_empty fake_portal.opened
  end

  test "404 when billing is off, even when signed out" do
    post account_billing_portal_path(@acme)
    assert_response :not_found
  end
end
