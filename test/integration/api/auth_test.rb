require "test_helper"

class Api::AuthTest < ActionDispatch::IntegrationTest
  INVALID = { "error" => "invalid_credentials" }.freeze

  setup do
    @user = users(:one)
  end

  def sign_in(**params)
    post api_v1_auth_url, params: { email_address: @user.email_address, password: valid_password }.merge(params), as: :json
  end

  test "correct credentials return a token that works on /me, once" do
    assert_difference -> { @user.api_tokens.count }, 1 do
      sign_in(device_name: "Pixel 9")
    end

    assert_response :created
    assert_equal "no-store", response.headers["Cache-Control"]
    plain = json_body["token"]
    assert plain.start_with?(ApiToken::PREFIX)
    assert_equal @user.id, json_body.dig("user", "id")
    assert_equal @user.email_address, json_body.dig("user", "email")

    token = @user.api_tokens.newest_first.first
    assert_equal "Pixel 9", token.name
    assert_not_equal plain, token.token_digest

    get api_v1_me_url, headers: bearer(plain)
    assert_response :ok
    assert_equal @user.id, json_body["id"]
  end

  test "the token is named API sign-in when no device name is given" do
    sign_in
    assert_response :created
    assert_equal "API sign-in", @user.api_tokens.newest_first.first.name
  end

  test "email is matched case-insensitively" do
    sign_in(email_address: "  #{@user.email_address.upcase} ")
    assert_response :created
  end

  test "signing out revokes only the token used for the request" do
    sign_in
    plain = json_body["token"]
    other = api_token_for(@user)

    delete api_v1_auth_url, headers: bearer(plain)
    assert_response :no_content

    get api_v1_me_url, headers: bearer(plain)
    assert_response :unauthorized
    assert ApiToken.find_by(token_digest: ApiToken.digest(plain)).revoked?

    get api_v1_me_url, headers: bearer(other)
    assert_response :ok
  end

  test "signing out without a valid token is a 401" do
    delete api_v1_auth_url
    assert_response :unauthorized
    assert_equal({ "error" => "unauthorized" }, json_body)
  end

  test "one user signing out can't touch another user's tokens" do
    mine = api_token_for(@user)
    theirs = api_token_for(users(:two))

    delete api_v1_auth_url, headers: bearer(mine)
    assert_response :no_content

    get api_v1_me_url, headers: bearer(theirs)
    assert_response :ok
    assert_equal users(:two).id, json_body["id"]
  end

  test "a signed-in token only reaches the user's own accounts" do
    sign_in
    plain = json_body["token"]
    others = users(:two).account_users.pluck(:account_id) - @user.account_users.pluck(:account_id)
    assert others.any?

    others.each do |account_id|
      get api_v1_account_url(account_id), headers: bearer(plain)
      assert_response :not_found
    end
  end

  test "every credential failure returns the same 401 and creates no token" do
    @user.update!(email_confirmed_at: nil)
    unconfirmed = @user.email_address

    deleted = users(:two)
    deleted_email = deleted.email_address
    deleted.soft_delete!

    attempts = [
      { email_address: users(:two).email_address, password: wrong_password },
      { email_address: "nobody-#{SecureRandom.hex(4)}@example.com", password: valid_password },
      { email_address: unconfirmed, password: valid_password },
      { email_address: deleted_email, password: valid_password },
      { email_address: "", password: "" },
      { email_address: [ unconfirmed ], password: { x: valid_password } }
    ]

    assert_no_difference -> { ApiToken.count } do
      attempts.each do |params|
        Rails.cache.clear
        post api_v1_auth_url, params: params, as: :json
        assert_response :unauthorized
        assert_equal INVALID, json_body
      end
    end
  end

  test "2FA users without a code get otp_required only after a correct password" do
    enable_two_factor_for(@user)

    sign_in
    assert_response :unauthorized
    assert_equal({ "error" => "otp_required" }, json_body)

    sign_in(password: wrong_password)
    assert_response :unauthorized
    assert_equal INVALID, json_body
  end

  test "2FA users sign in with a valid TOTP code" do
    secret = User.generate_otp_secret
    enable_two_factor_for(@user, secret)

    sign_in(otp_code: totp_code(secret))
    assert_response :created
    assert json_body["user"]["two_factor_enabled"]
  end

  test "a wrong TOTP code fails like any other credential" do
    secret = User.generate_otp_secret
    enable_two_factor_for(@user, secret)

    assert_no_difference -> { ApiToken.count } do
      sign_in(otp_code: wrong_totp_code(secret))
    end
    assert_response :unauthorized
    assert_equal INVALID, json_body
  end

  test "a valid code with the wrong password still fails" do
    secret = User.generate_otp_secret
    enable_two_factor_for(@user, secret)

    sign_in(password: wrong_password, otp_code: totp_code(secret))
    assert_response :unauthorized
    assert_equal INVALID, json_body
  end

  test "an unused recovery code works once" do
    recovery_codes = enable_two_factor_for(@user)
    code = recovery_codes.first

    sign_in(otp_code: code)
    assert_response :created

    Rails.cache.clear
    sign_in(otp_code: code)
    assert_response :unauthorized
    assert_equal INVALID, json_body
  end

  test "the 6th attempt in 15 minutes from one IP gets 429" do
    freeze_time do
      5.times do |i|
        post api_v1_auth_url, params: { email_address: "user#{i}@example.com", password: wrong_password }, as: :json
        assert_response :unauthorized
      end

      sign_in
      assert_response :too_many_requests
      assert_equal({ "error" => "rate_limited" }, json_body)

      travel 15.minutes + 1.second
      sign_in
      assert_response :created
    end
  end

  test "the 6th attempt in 15 minutes for one email gets 429 from any IP" do
    freeze_time do
      5.times do
        sign_in(password: wrong_password)
        assert_response :unauthorized
      end

      post api_v1_auth_url, params: { email_address: @user.email_address, password: valid_password },
        headers: { "REMOTE_ADDR" => "203.0.113.7" }, as: :json
      assert_response :too_many_requests

      post api_v1_auth_url, params: { email_address: users(:two).email_address, password: valid_password },
        headers: { "REMOTE_ADDR" => "203.0.113.8" }, as: :json
      assert_response :created
    end
  end

  test "sign-in reports when the active token limit is reached" do
    api_token_for(@user) while @user.api_tokens.active.count < ApiToken::MAX_ACTIVE_PER_USER

    assert_no_difference -> { ApiToken.count } do
      sign_in
    end
    assert_response :unprocessable_entity
    assert_equal "token_limit_reached", json_body["error"]
  end
end
