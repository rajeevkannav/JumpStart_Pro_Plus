require "test_helper"

# The sign-in challenge belongs to whoever just entered a correct password,
# never to an account or a URL id: owners, admins and members of any
# tenant complete it with their own codes only, and nothing about another
# tenant's user is reachable or usable from it.
class TwoFactorSignInAuthorizationTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)        # owns Acme
    @foreign_user = users(:two) # owns Globex (another tenant)
    @foreign_secret = User.generate_otp_secret
    @foreign_codes = enable_two_factor_for(@foreign_user, @foreign_secret)
  end

  test "owners, admins and members all complete the challenge with their own code" do
    admin = create_member(accounts(:acme), "admin")
    member = create_member(accounts(:acme), "member")

    [ @owner, admin, member ].each do |user|
      reset!
      secret = User.generate_otp_secret
      enable_two_factor_for(user, secret)

      post session_path, params: { email_address: user.email_address, password: valid_password }
      assert_redirected_to new_session_two_factor_path
      get new_session_two_factor_path
      assert_response :success

      post session_two_factor_path, params: { code: totp_code(secret) }
      assert_redirected_to root_path
      assert_equal 1, user.sessions.count, "#{user.email_address} signed in"
    end
  end

  test "another tenant's TOTP and recovery codes don't complete my challenge" do
    secret = User.generate_otp_secret
    enable_two_factor_for(@owner, secret)
    post session_path, params: { email_address: @owner.email_address, password: valid_password }

    post session_two_factor_path, params: { code: totp_code(@foreign_secret) }
    assert_response :unprocessable_entity
    post session_two_factor_path, params: { code: @foreign_codes.first }
    assert_response :unprocessable_entity

    assert_equal 0, Session.count
    assert_equal 10, @foreign_user.recovery_codes.unused.count
  end

  test "params can't switch the pending user to another tenant" do
    secret = User.generate_otp_secret
    enable_two_factor_for(@owner, secret)
    post session_path, params: { email_address: @owner.email_address, password: valid_password }

    post session_two_factor_path, params: { code: totp_code(@foreign_secret), user_id: @foreign_user.id, id: @foreign_user.id }
    assert_response :unprocessable_entity
    assert_equal 0, @foreign_user.sessions.count

    post session_two_factor_path, params: { code: totp_code(secret), user_id: @foreign_user.id }
    assert_redirected_to root_path
    assert_equal 1, @owner.sessions.count
    assert_equal 0, @foreign_user.sessions.count

    get current_account_path
    assert_no_match accounts(:globex).name, response.body
  end

  test "the challenge takes no ids, so there is nothing to enumerate" do
    get "/session/two_factor/#{@foreign_user.id}"
    assert_response :not_found
  end

  private
    def create_member(account, role)
      user = User.create!(email_address: "#{role}-#{SecureRandom.hex(4)}@example.com", password: valid_password)
      account.account_users.create!(user: user, role: role)
      user
    end
end
