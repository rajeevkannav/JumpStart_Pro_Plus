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

  test "stripe_url? accepts only https URLs on stripe.com" do
    %w[
      https://billing.stripe.com/p/session/test_abc
      https://invoice.stripe.com/i/acct_x/test_y
      https://stripe.com/x
    ].each { |url| assert Billing.stripe_url?(url), url }

    [
      nil, "", "javascript:alert(1)", "http://billing.stripe.com/p", "https://evil.example/p",
      "https://stripe.com.evil.example/p", "https://evilstripe.com/p", "https://user@billing.stripe.com/p",
      "//billing.stripe.com/p", "not a url"
    ].each { |url| assert_not Billing.stripe_url?(url), url.inspect }
  end

  test "the billing portal gateway refuses a URL that isn't Stripe's" do
    enable_billing
    account = accounts(:acme)
    customer = Pay::Stripe::Customer.create!(owner: account, processor: "stripe", processor_id: "cus_test_#{SecureRandom.alphanumeric(8)}", default: true)
    customer.define_singleton_method(:billing_portal) { |**| Data.define(:url).new(url: "https://evil.example/p") }
    account.define_singleton_method(:payment_processor) { customer }

    assert_raises(StripeBillingPortal::Error) do
      StripeBillingPortal.new.url_for(account: account, return_url: "https://example.com/billing")
    end
  end

  test "the billing portal gateway returns Stripe's portal URL for the account's Stripe customer" do
    enable_billing
    account = accounts(:acme)
    customer = Pay::Stripe::Customer.create!(owner: account, processor: "stripe", processor_id: "cus_test_#{SecureRandom.alphanumeric(8)}", default: true)
    requested = nil
    customer.define_singleton_method(:billing_portal) do |**options|
      requested = options
      Data.define(:url).new(url: "https://billing.stripe.com/p/session/test_x")
    end
    account.define_singleton_method(:payment_processor) { customer }

    assert_equal "https://billing.stripe.com/p/session/test_x",
      StripeBillingPortal.new.url_for(account: account, return_url: "https://example.com/billing")
    assert_equal({ return_url: "https://example.com/billing" }, requested)
  end
end
