require "test_helper"

# With no provider env vars the app works exactly as before: no buttons,
# and every /auth route 404s.
class OauthDisabledTest < ActionDispatch::IntegrationTest
  include OmniauthTestHelper

  test "no provider buttons on sign-in, sign-up or settings" do
    [ new_session_path, new_registration_path ].each do |path|
      get path
      assert_response :success
      assert_no_match "Continue with", response.body
      assert_select "form[action^='/auth/']", count: 0
    end

    sign_in_as users(:two)
    get settings_connected_accounts_path
    assert_response :success
    assert_no_match "Connect another account", response.body
  end

  test "the auth routes return 404" do
    post "/auth/github"
    assert_response :not_found

    get "/auth/github"
    assert_response :not_found

    post "/auth/google_oauth2"
    assert_response :not_found

    get "/auth/github/callback"
    assert_response :not_found
  end

  test "an unknown provider 404s" do
    enable_oauth_providers

    post "/auth/myspace"
    assert_response :not_found
  end

  test "password sign-in keeps working" do
    sign_in_as users(:one)
    assert_redirected_to root_path
  end
end
