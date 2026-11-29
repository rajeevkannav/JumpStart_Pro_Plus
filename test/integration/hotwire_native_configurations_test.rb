require "test_helper"

class HotwireNativeConfigurationsTest < ActionDispatch::IntegrationTest
  MODAL_PATHS = %w[
    /session/new /registration/new /session/two_factor /sudo/new /passwords/new
    /settings/two_factor /settings/api_tokens/new /settings/account/delete
  ].freeze
  DEFAULT_PATHS = %w[ / /account /notifications /whats_new ].freeze
  EXTERNAL_PATHS = %w[
    /accounts/1/checkout/new /accounts/1/support_pack/new /accounts/1/billing_portal /auth/github /auth/google_oauth2
  ].freeze

  test "iOS configuration locks the JSON shape" do
    get "/configurations/ios_v1.json"

    assert_response :success
    assert_equal "application/json", response.media_type
    assert_equal expected_rules(
      default: {},
      modal: { "modal_style" => "large" },
      external: { "view_controller" => "safari" }
    ), response.parsed_body
  end

  test "Android configuration locks the JSON shape" do
    get "/configurations/android_v1.json"

    assert_response :success
    assert_equal "application/json", response.media_type
    assert_equal expected_rules(
      default: { "uri" => "hotwire://fragment/web" },
      modal: { "uri" => "hotwire://fragment/web/modal/sheet" },
      external: { "uri" => "hotwire://fragment/web" }
    ), response.parsed_body
  end

  test "both platforms are identical except for platform-specific keys" do
    platform_keys = %w[ uri modal_style view_controller ]
    bodies = %w[ ios_v1 android_v1 ].map do |name|
      get "/configurations/#{name}.json"
      body = response.parsed_body
      body["rules"].each { |rule| rule["properties"].except!(*platform_keys) }
      body
    end

    assert_equal bodies.first, bodies.last
  end

  test "is public and cached for five minutes" do
    get "/configurations/ios_v1.json"

    assert_response :success
    cache_control = response.headers["Cache-Control"]
    assert_includes cache_control, "max-age=300"
    assert_includes cache_control, "public"
    assert_nil cookies[:session_id]
  end

  test "signed-in and signed-out visitors get the same configuration with no user data" do
    get "/configurations/android_v1.json"
    anonymous = response.body

    user = users(:one)
    sign_in_as user
    get "/configurations/android_v1.json"

    assert_response :success
    assert_equal anonymous, response.body
    assert_not_includes response.body, user.email_address
  end

  test "unknown platforms, versions and formats are a 404" do
    %w[
      /configurations/windows_v1.json /configurations/ios_v2.json
      /configurations/ios_v1 /configurations/ios_v1.html
    ].each do |path|
      get path
      assert_response :not_found, path
    end
  end

  test "rules route forms to modals, main pages to pushes and Stripe/OAuth outside the app" do
    %w[ ios_v1 android_v1 ].each do |name|
      get "/configurations/#{name}.json"
      rules = response.parsed_body["rules"]

      MODAL_PATHS.each { |path| assert_equal "modal", resolve(rules, path)["context"], "#{name} #{path}" }
      DEFAULT_PATHS.each do |path|
        properties = resolve(rules, path)
        assert_equal "default", properties["context"], "#{name} #{path}"
        assert_equal "default", properties["presentation"], "#{name} #{path}"
      end
      EXTERNAL_PATHS.each { |path| assert_equal true, resolve(rules, path)["open_externally"], "#{name} #{path}" }
      assert_equal "default", resolve(rules, "/accounts/1/billing")["context"], name
    end
  end

  private
    # Mimics Hotwire Native: every matching rule is merged in order.
    def resolve(rules, path)
      rules.select { |rule| rule["patterns"].any? { |pattern| Regexp.new(pattern).match?(path) } }
        .reduce({}) { |merged, rule| merged.merge(rule["properties"]) }
    end

    def expected_rules(default:, modal:, external:)
      {
        "settings" => {},
        "rules" => [
          { "patterns" => [ ".*" ], "properties" => { "context" => "default", "pull_to_refresh_enabled" => true }.merge(default) },
          {
            "patterns" => [ "/new$", "/edit$", "^/session/new$", "^/session/two_factor$", "^/registration/new$",
                            "^/passwords/new$", "^/sudo/new$", "^/settings/.*" ],
            "properties" => { "context" => "modal", "pull_to_refresh_enabled" => false }.merge(modal)
          },
          {
            "patterns" => [ "^/$", "^/account$", "^/notifications$", "^/whats_new$" ],
            "properties" => { "context" => "default", "presentation" => "default", "pull_to_refresh_enabled" => true }.merge(default)
          },
          {
            "patterns" => [ "^/accounts/[^/]+/checkout/new$", "^/accounts/[^/]+/support_pack/new$",
                            "^/accounts/[^/]+/billing_portal$", "^/auth/.*" ],
            "properties" => { "context" => "default", "presentation" => "none", "open_externally" => true }.merge(external)
          }
        ]
      }
    end
end
