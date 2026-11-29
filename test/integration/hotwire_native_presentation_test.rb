require "test_helper"

# Inside the Hotwire Native apps the web top bar and footer are hidden (the app
# shows native titles and tabs). It changes presentation only, never access.
class HotwireNativePresentationTest < ActionDispatch::IntegrationTest
  NATIVE = { "User-Agent" => "Mozilla/5.0 (Linux; Android 14) JumpStartProPlus/1.0 Hotwire Native Android; Turbo Native Android" }.freeze
  BROWSER = { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 Safari/605.1.15" }.freeze

  test "browsers get the web navigation and footer" do
    get new_session_path, headers: BROWSER
    assert_response :success
    assert_select "nav[aria-label=Main]"
    assert_select "footer"
    assert_select "nav[aria-label=Footer]"
  end

  test "native apps get the page without web navigation and footer" do
    get new_session_path, headers: NATIVE
    assert_response :success
    assert_select "nav[aria-label=Main]", count: 0
    assert_select "footer", count: 0
    assert_select "main h1", "Sign in"
    assert_select "main form"
  end

  test "signed-in pages drop the chrome in the app but keep the content" do
    sign_in_as users(:one)

    get accounts_path, headers: NATIVE
    assert_response :success
    assert_select "nav[aria-label=Main]", count: 0
    assert_select "footer", count: 0
    assert_select "main h1", "Your accounts"
    assert_no_match users(:one).email_address, css_select("body > header").text

    get accounts_path, headers: BROWSER
    assert_select "nav[aria-label=Main]", text: /Sign out/
  end

  test "browser titles name the page and the product" do
    get new_session_path, headers: BROWSER
    assert_select "title", "Sign in · JumpStart Pro Plus"

    get new_registration_path, headers: BROWSER
    assert_select "title", "Sign up · JumpStart Pro Plus"

    get new_password_path, headers: BROWSER
    assert_select "title", "Forgot your password? · JumpStart Pro Plus"
  end

  test "native titles are just the screen name" do
    get new_session_path, headers: NATIVE
    assert_select "title", "Sign in"

    sign_in_as users(:one)
    get settings_sessions_path, headers: NATIVE
    assert_select "title", "Active sessions"

    get account_path(accounts(:acme)), headers: NATIVE
    assert_select "title", accounts(:acme).name
  end

  test "core signed-in pages have meaningful titles" do
    sign_in_as users(:one)
    {
      accounts_path => "Your accounts",
      notifications_path => "Notifications",
      whats_new_path => "What's new",
      settings_api_tokens_path => "API tokens",
      settings_two_factor_path => "Two-factor authentication"
    }.each do |path, title|
      get path, headers: BROWSER
      assert_response :success, path
      assert_select "title", "#{title} · JumpStart Pro Plus"
    end
  end

  test "pages without a title fall back to the product name" do
    get root_path, headers: BROWSER
    assert_select "title", /JumpStart Pro Plus/
  end

  test "the native user agent grants no extra access" do
    get accounts_path, headers: NATIVE
    assert_redirected_to new_session_path

    get account_path(accounts(:acme)), headers: NATIVE
    assert_redirected_to new_session_path

    get staff_dashboard_path, headers: BROWSER
    browser_status = response.status
    get staff_dashboard_path, headers: NATIVE
    assert_equal browser_status, response.status
    assert_not response.successful?

    sign_in_as users(:two)
    get account_path(accounts(:acme)), headers: NATIVE
    assert_response :not_found

    patch account_path(accounts(:acme)), params: { account: { name: "Hijacked" } }, headers: NATIVE
    assert_response :not_found
    assert_equal "Acme", accounts(:acme).reload.name
  end
end
