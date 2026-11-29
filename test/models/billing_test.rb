require "test_helper"

class BillingTest < ActiveSupport::TestCase
  test "disabled with no Stripe keys" do
    assert_not Billing.enabled?
    assert_not Billing.live_keys?
  end

  test "enabled with test-mode public and secret keys" do
    enable_billing
    assert Billing.enabled?
    assert_not Billing.live_keys?
  end

  test "disabled with only one of the keys" do
    ENV[Billing::PUBLIC_KEY_ENV] = stripe_key("pk", "test")
    assert_not Billing.enabled?

    ENV.delete(Billing::PUBLIC_KEY_ENV)
    ENV[Billing::SECRET_KEY_ENV] = stripe_key("sk", "test")
    assert_not Billing.enabled?
  end

  test "disabled with blank keys" do
    ENV[Billing::PUBLIC_KEY_ENV] = ""
    ENV[Billing::SECRET_KEY_ENV] = " "
    assert_not Billing.enabled?
  end

  test "disabled with live keys" do
    use_live_stripe_keys
    assert_not Billing.enabled?
    assert Billing.live_keys?
  end

  test "disabled when a live key is mixed with a test key" do
    ENV[Billing::PUBLIC_KEY_ENV] = stripe_key("pk", "test")
    ENV[Billing::SECRET_KEY_ENV] = stripe_key("sk", "live")
    assert_not Billing.enabled?
    assert Billing.live_keys?
  end

  test "disabled when the keys are swapped" do
    ENV[Billing::PUBLIC_KEY_ENV] = stripe_key("sk", "test")
    ENV[Billing::SECRET_KEY_ENV] = stripe_key("pk", "test")
    assert_not Billing.enabled?
  end

  test "logs one warning line for live keys, without the keys" do
    use_live_stripe_keys
    output = StringIO.new

    assert Billing.warn_about_live_keys(Logger.new(output))
    assert_equal 1, output.string.lines.size
    assert_match "billing stays disabled", output.string
    assert_no_match ENV[Billing::SECRET_KEY_ENV], output.string
    assert_no_match ENV[Billing::PUBLIC_KEY_ENV], output.string
  end

  test "logs nothing for test keys or no keys" do
    output = StringIO.new
    assert_not Billing.warn_about_live_keys(Logger.new(output))

    enable_billing
    assert_not Billing.warn_about_live_keys(Logger.new(output))
    assert_empty output.string
  end

  test "Pay gets the Stripe secret key only while billing is enabled" do
    use_live_stripe_keys
    assert_nil Pay::Stripe.private_key
    assert_nil Pay::Stripe.public_key

    enable_billing
    assert_equal ENV[Billing::SECRET_KEY_ENV], Pay::Stripe.private_key
    assert_equal ENV[Billing::PUBLIC_KEY_ENV], Pay::Stripe.public_key
  end

  test "only the Stripe webhook is routed under /pay; Pay's engine is not mounted" do
    assert_equal({ controller: "stripe_webhooks", action: "create" },
      Rails.application.routes.recognize_path("/pay/webhooks/stripe", method: :post))
    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path("/pay/payments/1", method: :get)
    end
  end

  test "webhooks are enabled only with test keys and a signing secret" do
    assert_not Billing.webhooks_enabled?

    ENV[Billing::WEBHOOK_SECRET_ENV] = "whsec_#{SecureRandom.alphanumeric(24)}"
    assert_not Billing.webhooks_enabled?, "no keys"

    use_live_stripe_keys
    assert_not Billing.webhooks_enabled?, "live keys"

    enable_billing
    assert Billing.webhooks_enabled?
    assert_equal ENV[Billing::WEBHOOK_SECRET_ENV], Pay::Stripe.signing_secret

    ENV.delete(Billing::WEBHOOK_SECRET_ENV)
    assert_not Billing.webhooks_enabled?, "no secret"
  end
end
