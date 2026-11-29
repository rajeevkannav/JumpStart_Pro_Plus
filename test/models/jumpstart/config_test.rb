require "test_helper"

class Jumpstart::ConfigTest < ActiveSupport::TestCase
  def secret = SecureRandom.alphanumeric(24)

  def all_set_env
    {
      "STRIPE_PUBLIC_KEY" => "pk_test_#{secret}", "STRIPE_SECRET_KEY" => "sk_test_#{secret}",
      "STRIPE_WEBHOOK_SECRET" => secret, "STRIPE_PRICE_PRO_MONTHLY" => secret,
      "STRIPE_PRICE_PRO_YEARLY" => secret, "STRIPE_PRICE_SUPPORT_PACK" => secret,
      "GITHUB_CLIENT_ID" => secret, "GITHUB_CLIENT_SECRET" => secret,
      "GOOGLE_CLIENT_ID" => secret, "GOOGLE_CLIENT_SECRET" => secret,
      "RESEND_API_KEY" => secret, "MAIL_FROM" => "App <hello@example.com>",
      "APP_HOST" => "app.example.com", "SOLID_QUEUE_IN_PUMA" => "1",
      "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY" => secret,
      "ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY" => secret,
      "ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT" => secret
    }
  end

  def by_name(checks) = checks.index_by(&:name)

  test "lists every expected check" do
    names = Jumpstart::Config.checks({}).map(&:name)
    assert_equal [
      "Billing", "Stripe webhooks", "Pro monthly price", "Pro yearly price", "Support pack price",
      "GitHub sign-in", "Google sign-in", "Email delivery", "App host", "Solid Queue in Puma",
      "Active Record encryption keys"
    ], names
  end

  test "every check is on when its variables are present" do
    Jumpstart::Config.checks(all_set_env).each do |check|
      assert check.on?, "#{check.name} should be on"
    end
  end

  test "every check is off when its variables are blank" do
    blank = all_set_env.transform_values { "" }
    Jumpstart::Config.checks(blank).each do |check|
      assert_not check.on?, "#{check.name} should be off"
    end
    Jumpstart::Config.checks({}).each do |check|
      assert_not check.on?, "#{check.name} should be off when unset"
    end
  end

  test "each check turns off when any one of its variables is blank" do
    Jumpstart::Config.checks({}).each do |check|
      check.env_vars.each do |var|
        env = all_set_env.merge(var => " ")
        assert_not by_name(Jumpstart::Config.checks(env)).fetch(check.name).on?,
          "#{check.name} should be off without #{var}"
      end
    end
  end

  test "billing stays off with live keys" do
    env = all_set_env.merge("STRIPE_PUBLIC_KEY" => "pk_live_#{secret}", "STRIPE_SECRET_KEY" => "sk_live_#{secret}")
    assert_not by_name(Jumpstart::Config.checks(env)).fetch("Billing").on?
  end

  test "checks carry no values, only names" do
    env = all_set_env
    dumped = Jumpstart::Config.checks(env).map(&:to_h).inspect
    env.each_value { |value| assert_not_includes dumped, value }
  end

  test "reads non-secret defaults from config/jumpstart.yml" do
    assert_equal "JumpStart Pro Plus", Jumpstart::Config.app_name
    assert_equal "support@example.com", Jumpstart::Config.support_email
    assert_equal 14, Jumpstart::Config.trial_days
    assert_equal true, Jumpstart::Config.features["announcements"]
  end
end
