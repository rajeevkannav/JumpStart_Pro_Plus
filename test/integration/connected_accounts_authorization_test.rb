require "test_helper"

# Connected accounts belong to a user, not a tenant: owners, admins and
# members of any account manage only their own, and nothing of account A's
# people is reachable from account B (foreign ids are 404, never 403).
class ConnectedAccountsAuthorizationTest < ActionDispatch::IntegrationTest
  include OmniauthTestHelper

  setup do
    enable_oauth_providers
    @owner = users(:one)                         # owns Acme
    @foreign_connection = connected_accounts(:two_google) # Globex owner's
  end

  test "owners, admins and members can list and disconnect their own connections" do
    admin = create_member(accounts(:acme), "admin")
    member = create_member(accounts(:acme), "member")

    [ @owner, admin, member ].each do |user|
      reset!
      connection = user.connected_accounts.find_or_create_by!(provider: "github") { |c| c.uid = "gh-#{user.id}" }
      sign_in_as user

      get settings_connected_accounts_path
      assert_response :success, "#{user.email_address} lists"

      delete settings_connected_account_path(connection)
      assert_redirected_to settings_connected_accounts_path
      assert_not ConnectedAccount.exists?(connection.id), "#{user.email_address} disconnects"
    end
  end

  test "nobody can see or disconnect another tenant's connection" do
    admin = create_member(accounts(:acme), "admin")
    member = create_member(accounts(:acme), "member")

    [ @owner, admin, member ].each do |user|
      reset!
      sign_in_as user

      get settings_connected_accounts_path
      assert_no_match @foreign_connection.email, response.body

      delete settings_connected_account_path(@foreign_connection)
      assert_response :not_found
    end

    assert ConnectedAccount.exists?(@foreign_connection.id)
  end

  test "a teammate in the same account can't disconnect the owner's connection" do
    member = create_member(accounts(:acme), "member")
    sign_in_as member

    delete settings_connected_account_path(connected_accounts(:one_github))
    assert_response :not_found
    assert ConnectedAccount.exists?(connected_accounts(:one_github).id)
  end

  test "switching to another account doesn't expose its people's connections" do
    sign_in_as @owner
    post account_switch_path(accounts(:acme))

    delete settings_connected_account_path(@foreign_connection)
    assert_response :not_found
  end

  test "signed-out visitors are sent to sign in and nothing changes" do
    delete settings_connected_account_path(@foreign_connection)
    assert_redirected_to new_session_path
    assert ConnectedAccount.exists?(@foreign_connection.id)
  end

  test "signing in with account B's identity never lands in account A" do
    mock_oauth(:google_oauth2, uid: @foreign_connection.uid, email: "two@example.com")
    oauth_sign_in(:google_oauth2)

    get accounts_path
    assert_match "Globex", response.body
    assert_no_match "Acme", response.body
  end

  private
    def create_member(account, role)
      user = User.create!(email_address: "#{role}-#{SecureRandom.hex(4)}@example.com", password: valid_password)
      account.account_users.create!(user: user, role: role)
      user
    end
end
