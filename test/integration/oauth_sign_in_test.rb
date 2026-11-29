require "test_helper"

class OauthSignInTest < ActionDispatch::IntegrationTest
  include OmniauthTestHelper

  setup { enable_oauth_providers }

  test "sign-in and sign-up pages show the provider buttons when enabled" do
    [ new_session_path, new_registration_path ].each do |path|
      get path
      assert_response :success
      assert_select "form[action='/auth/github'][method=post] button", text: "Continue with GitHub"
      assert_select "form[action='/auth/google_oauth2'][method=post] button", text: "Continue with Google"
    end
  end

  test "only the provider whose env vars are set is shown and routed" do
    disable_oauth_providers
    enable_oauth_providers("github")

    get new_session_path
    assert_match "Continue with GitHub", response.body
    assert_no_match "Continue with Google", response.body

    post "/auth/google_oauth2"
    assert_response :not_found
  end

  test "signing up with GitHub creates a confirmed user with a personal account and no password" do
    mock_oauth(:github, uid: "555", email: "New.Person@Example.com")

    assert_difference -> { User.count } => 1, -> { Account.count } => 1, -> { ConnectedAccount.count } => 1 do
      oauth_sign_in(:github)
    end

    assert_redirected_to root_path
    user = User.find_by!(email_address: "new.person@example.com")
    assert user.email_confirmed?
    assert_not user.password_set?
    assert_equal "owner", user.personal_account.role_for(user)
    assert_equal [ [ "github", "555" ] ], user.connected_accounts.pluck(:provider, :uid)
    assert_equal 1, user.sessions.count

    follow_redirect!
    assert_match "Welcome! You signed up with GitHub.", response.body
    assert_match "new.person@example.com", response.body
  end

  test "signing up with Google works the same way" do
    mock_oauth(:google_oauth2, uid: "g-1", email: "gina@example.com")

    oauth_sign_in(:google_oauth2)

    assert_redirected_to root_path
    assert User.find_by!(email_address: "gina@example.com").connected_accounts.exists?(provider: "google_oauth2", uid: "g-1")
  end

  test "an existing connection signs that user in" do
    user = users(:one)
    mock_oauth(:github, uid: connected_accounts(:one_github).uid, email: "whatever@example.com")

    assert_no_difference -> { User.count } do
      oauth_sign_in(:github)
    end

    assert_redirected_to root_path
    assert_equal 1, user.sessions.count
    follow_redirect!
    assert_match user.email_address, response.body
  end

  test "a provider email that matches an existing user is not auto-linked" do
    user = users(:two)
    mock_oauth(:github, uid: "attacker-1", email: user.email_address)

    assert_no_difference -> { User.count } do
      assert_no_difference -> { ConnectedAccount.count } do
        oauth_sign_in(:github)
      end
    end

    assert_redirected_to new_session_path
    assert_equal 0, user.sessions.count
    follow_redirect!
    assert_match "Sign in with your password, then connect GitHub from Settings", response.body
  end

  test "an unverified provider email doesn't create an account" do
    mock_oauth(:google_oauth2, uid: "g-2", email: "unverified@example.com", verified: false)

    assert_no_difference -> { User.count } do
      oauth_sign_in(:google_oauth2)
    end

    assert_redirected_to new_session_path
    assert_equal 0, Session.count
  end

  test "two-factor authentication still applies after OAuth sign-in" do
    user = users(:one)
    secret = User.generate_otp_secret
    enable_two_factor_for(user, secret)
    mock_oauth(:github, uid: connected_accounts(:one_github).uid, email: user.email_address)

    oauth_sign_in(:github)

    assert_redirected_to new_session_two_factor_path
    assert_equal 0, user.sessions.count

    post session_two_factor_path, params: { code: totp_code(secret) }
    assert_redirected_to root_path
    assert_equal 1, user.sessions.count
  end

  test "a deleted user's connection is gone, so the identity can't sign in to it" do
    user = users(:one)
    user.soft_delete!
    mock_oauth(:github, uid: "1001", email: "fresh@example.com")

    oauth_sign_in(:github)

    assert_equal 0, user.sessions.count
    assert User.find_by!(email_address: "fresh@example.com").connected_accounts.exists?(uid: "1001")
  end

  test "a provider failure goes back to sign-in with a message" do
    OmniAuth.config.mock_auth[:github] = :access_denied

    oauth_sign_in(:github)
    assert_redirected_to %r{/auth/failure}
    follow_redirect!
    assert_redirected_to new_session_path
    assert_equal 0, Session.count
  end

  test "the request phase only accepts POST" do
    get "/auth/github"
    assert_response :not_found
  end

  test "the callback ignores identities passed in params" do
    get "/auth/github/callback", params: { uid: "1001", provider: "github" }

    assert_redirected_to new_session_path
    assert_equal 0, Session.count
  end
end
