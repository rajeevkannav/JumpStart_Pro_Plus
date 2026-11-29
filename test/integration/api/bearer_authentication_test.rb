require "test_helper"

class Api::BearerAuthenticationTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
  end

  test "no token is unauthorized" do
    get api_v1_me_url

    assert_unauthorized
  end

  test "malformed authorization headers are unauthorized" do
    plain = api_token_for(@user)

    [ "Bearer", "Bearer ", "Token #{plain}", "bearer#{plain}", "Bearer #{plain} extra", "Basic #{plain}", plain ].each do |header|
      get api_v1_me_url, headers: { "Authorization" => header }

      assert_unauthorized header
    end
  end

  test "an unknown token is unauthorized" do
    get api_v1_me_url, headers: bearer(ApiToken::PREFIX + SecureRandom.urlsafe_base64(ApiToken::BYTES))

    assert_unauthorized
  end

  test "a revoked token is unauthorized" do
    plain = api_token_for(@user)
    ApiToken.find_by!(token_digest: ApiToken.digest(plain)).revoke!

    get api_v1_me_url, headers: bearer(plain)

    assert_unauthorized
  end

  test "an expired token is unauthorized" do
    plain = api_token_for(@user, expires_in: 30.days)

    travel 31.days do
      get api_v1_me_url, headers: bearer(plain)
    end

    assert_unauthorized
  end

  test "a soft-deleted user's token is unauthorized" do
    plain = api_token_for(@user)
    @user.soft_delete!

    get api_v1_me_url, headers: bearer(plain)

    assert_unauthorized
  end

  test "a valid token is authorized without a session cookie" do
    get api_v1_me_url, headers: bearer(api_token_for(@user))

    assert_response :ok
    assert_equal "application/json", response.media_type
    assert_nil response.headers["WWW-Authenticate"]
    assert_empty response.cookies
    assert_not response.headers["Set-Cookie"].to_s.include?("session_id")
  end

  test "a browser session cookie alone doesn't authenticate the API" do
    sign_in_as(@user)

    get api_v1_me_url

    assert_unauthorized
  end

  test "last_used_at is written at most once a minute" do
    plain = api_token_for(@user)
    token = ApiToken.find_by!(token_digest: ApiToken.digest(plain))
    assert_nil token.last_used_at

    freeze_time do
      get api_v1_me_url, headers: bearer(plain)
      first_use = token.reload.last_used_at
      assert_equal Time.current, first_use

      travel 30.seconds
      get api_v1_me_url, headers: bearer(plain)
      assert_equal first_use, token.reload.last_used_at

      travel 1.minute
      get api_v1_me_url, headers: bearer(plain)
      assert_equal Time.current, token.reload.last_used_at
    end
  end

  test "unauthenticated requests don't touch any token" do
    plain = api_token_for(@user)
    token = ApiToken.find_by!(token_digest: ApiToken.digest(plain))

    get api_v1_me_url, headers: bearer(plain + "x")

    assert_unauthorized
    assert_nil token.reload.last_used_at
  end

  private
    def assert_unauthorized(message = nil)
      assert_response :unauthorized, message
      assert_equal({ "error" => "unauthorized" }, json_body, message)
      assert_match(/\ABearer realm=/, response.headers["WWW-Authenticate"], message)
    end
end
