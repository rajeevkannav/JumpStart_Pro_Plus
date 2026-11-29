require "test_helper"

# /staff/config shows staff which settings are on, by name only. Everyone
# else gets a 404, and no secret value (or any fragment of one) is rendered.
class Staff::ConfigurationsControllerTest < ActionDispatch::IntegrationTest
  CONFIG_ENV = %w[
    STRIPE_PUBLIC_KEY STRIPE_SECRET_KEY STRIPE_WEBHOOK_SECRET
    STRIPE_PRICE_PRO_MONTHLY STRIPE_PRICE_PRO_YEARLY STRIPE_PRICE_SUPPORT_PACK
    GITHUB_CLIENT_ID GITHUB_CLIENT_SECRET GOOGLE_CLIENT_ID GOOGLE_CLIENT_SECRET
    RESEND_API_KEY MAIL_FROM APP_HOST SOLID_QUEUE_IN_PUMA
    ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY
    ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT
  ].freeze

  setup do
    @stashed_env = CONFIG_ENV.to_h { |key| [ key, ENV[key] ] }
    CONFIG_ENV.each { |key| ENV.delete(key) }
    @staff = User.create!(email_address: "staff@example.com", password: valid_password)
    @staff.update!(staff: true)
  end

  teardown do
    @stashed_env.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end

  # Distinctive random values, built at runtime (no key-like literals).
  def set_all_config_env
    CONFIG_ENV.to_h do |key|
      value = case key
      when "STRIPE_PUBLIC_KEY" then "pk_test_#{SecureRandom.alphanumeric(24)}"
      when "STRIPE_SECRET_KEY" then "sk_test_#{SecureRandom.alphanumeric(24)}"
      else "Zq#{SecureRandom.alphanumeric(22)}"
      end
      ENV[key] = value
      [ key, value ]
    end
  end

  def status_of(name)
    css_select("#staff-config-check-#{name.parameterize} .staff-config-status").first&.text&.strip
  end

  test "signed-out visitors get a 404" do
    get staff_configuration_path
    assert_response :not_found
  end

  test "signed-in non-staff get a 404" do
    sign_in_as users(:one)
    get staff_configuration_path
    assert_response :not_found
  end

  test "a soft-deleted staff user gets a 404" do
    sign_in_as @staff
    @staff.update_column(:deleted_at, Time.current)
    get staff_configuration_path
    assert_response :not_found
  end

  test "staff see the page, which says changes go through Railway env vars and has no form" do
    sign_in_as @staff
    get staff_configuration_path
    assert_response :success
    assert_select "h1", "Configuration"
    assert_match "environment variables on Railway", response.body
    assert_select "main form", count: 0
  end

  test "the staff dashboard links to the configuration page" do
    sign_in_as @staff
    get staff_dashboard_path
    assert_select "a[href=?]", staff_configuration_path, text: "Configuration"
  end

  test "every check is off when nothing is set" do
    sign_in_as @staff
    get staff_configuration_path
    Jumpstart::Config.checks.each do |check|
      assert_equal "Off", status_of(check.name), "#{check.name} should be off"
    end
  end

  test "every check is on when its variables are set" do
    set_all_config_env
    sign_in_as @staff
    get staff_configuration_path
    Jumpstart::Config.checks.each do |check|
      assert_equal "On", status_of(check.name), "#{check.name} should be on"
    end
  end

  test "a blank variable turns its check off" do
    set_all_config_env
    ENV["RESEND_API_KEY"] = ""
    sign_in_as @staff
    get staff_configuration_path
    assert_equal "Off", status_of("Email delivery")
    assert_equal "On", status_of("App host")
  end

  test "no secret value, or any fragment of one, appears in the page" do
    values = set_all_config_env
    sign_in_as @staff
    get staff_configuration_path
    assert_response :success

    body = response.body
    values.each do |key, value|
      assert_not_includes body, value, "#{key} leaked"
      # Any 8-character window of the random part.
      random = value.sub(/\A(pk_test_|sk_test_|Zq)/, "")
      random.chars.each_cons(8) do |fragment|
        assert_not_includes body, fragment.join, "a fragment of #{key} leaked"
      end
    end
  end
end
