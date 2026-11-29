require "test_helper"

class Settings::ConnectedAccountsControllerTest < ActionDispatch::IntegrationTest
  include OmniauthTestHelper

  setup do
    @user = users(:one)
    @connection = connected_accounts(:one_github)
    enable_oauth_providers
  end

  test "index requires sign-in" do
    get settings_connected_accounts_path
    assert_redirected_to new_session_path
  end

  test "index lists my connections and offers the providers I haven't connected" do
    sign_in_as @user
    get settings_connected_accounts_path

    assert_response :success
    assert_select "h1", "Connected accounts"
    assert_match "GitHub", response.body
    assert_match @connection.email, response.body
    assert_select "button", text: "Connect Google"
    assert_select "button", text: "Connect GitHub", count: 0
  end

  test "disconnecting requires sudo" do
    sign_in_as @user
    travel 16.minutes

    delete settings_connected_account_path(@connection)
    assert_redirected_to new_sudo_path(return_to: settings_connected_accounts_path)
    assert ConnectedAccount.exists?(@connection.id)

    post sudo_path, params: { password: valid_password, return_to: settings_connected_accounts_path }
    delete settings_connected_account_path(@connection)
    assert_redirected_to settings_connected_accounts_path
    assert_not ConnectedAccount.exists?(@connection.id)
  end

  test "disconnecting in sudo mode removes the connection" do
    sign_in_as @user

    delete settings_connected_account_path(@connection)

    assert_redirected_to settings_connected_accounts_path
    assert_not ConnectedAccount.exists?(@connection.id)
    follow_redirect!
    assert_match "GitHub is disconnected.", response.body
  end

  test "can't remove the last way to sign in when there's no password" do
    mock_oauth(:google_oauth2, uid: "solo", email: "solo@example.com")
    oauth_sign_in(:google_oauth2)
    user = User.find_by!(email_address: "solo@example.com")
    connection = user.connected_accounts.sole

    delete settings_connected_account_path(connection)

    assert_redirected_to settings_connected_accounts_path
    assert ConnectedAccount.exists?(connection.id)
    follow_redirect!
    assert_match "your only way to sign in", response.body
  end

  test "a passwordless user can disconnect one of two connections" do
    mock_oauth(:google_oauth2, uid: "duo", email: "duo@example.com")
    oauth_sign_in(:google_oauth2)
    user = User.find_by!(email_address: "duo@example.com")
    github = user.connected_accounts.create!(provider: "github", uid: "duo-gh")

    delete settings_connected_account_path(github)

    assert_redirected_to settings_connected_accounts_path
    assert_equal [ "google_oauth2" ], user.connected_accounts.pluck(:provider)
  end

  test "connecting from settings links the identity to me" do
    sign_in_as @user
    mock_oauth(:google_oauth2, uid: "one-google", email: "one.alt@example.com")

    assert_difference -> { @user.connected_accounts.count } => 1 do
      oauth_sign_in(:google_oauth2, origin: settings_connected_accounts_path)
    end
    assert_redirected_to settings_connected_accounts_path

    # The new connection now signs me in.
    delete session_path
    oauth_sign_in(:google_oauth2)
    assert_redirected_to root_path
    assert_equal 1, @user.sessions.count
  end

  test "connecting requires sudo" do
    sign_in_as @user
    travel 16.minutes
    mock_oauth(:google_oauth2, uid: "late", email: "late@example.com")

    assert_no_difference -> { ConnectedAccount.count } do
      oauth_sign_in(:google_oauth2)
    end
    assert_redirected_to new_sudo_path(return_to: settings_connected_accounts_path)
  end

  test "can't connect an identity that belongs to someone else" do
    sign_in_as @user
    mock_oauth(:google_oauth2, uid: connected_accounts(:two_google).uid, email: "two@example.com")

    assert_no_difference -> { ConnectedAccount.count } do
      oauth_sign_in(:google_oauth2)
    end
    assert_redirected_to settings_connected_accounts_path
    assert_equal users(:two), connected_accounts(:two_google).reload.user
  end

  test "a passwordless user confirms sudo with their provider" do
    mock_oauth(:github, uid: "nopw", email: "nopw@example.com")
    oauth_sign_in(:github)
    travel 16.minutes

    get new_sudo_path(return_to: settings_connected_accounts_path)
    assert_response :success
    assert_select "input[type=password]", count: 0
    assert_select "button", text: "Confirm with GitHub"

    oauth_sign_in(:github, origin: settings_connected_accounts_path)
    assert_redirected_to settings_connected_accounts_path

    user = User.find_by!(email_address: "nopw@example.com")
    user.connected_accounts.create!(provider: "google_oauth2", uid: "nopw-g")
    delete settings_connected_account_path(user.connected_accounts.find_by!(provider: "google_oauth2"))
    assert_redirected_to settings_connected_accounts_path
    assert_equal [ "github" ], user.connected_accounts.pluck(:provider)
  end

  test "an off-site origin is never used as the redirect after confirming" do
    sign_in_as @user
    mock_oauth(:github, uid: @connection.uid, email: @user.email_address)

    oauth_sign_in(:github, origin: "https://evil.example.com/")
    assert_redirected_to settings_connected_accounts_path
  end
end
