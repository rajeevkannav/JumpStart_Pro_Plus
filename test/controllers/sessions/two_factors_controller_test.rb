require "test_helper"

class Sessions::TwoFactorsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @secret = User.generate_otp_secret
    @recovery_codes = enable_two_factor_for(@user, @secret)
  end

  test "routes live under /session/two_factor" do
    assert_equal "/session/two_factor", new_session_two_factor_path
    assert_equal "/session/two_factor", session_two_factor_path
  end

  test "a correct password alone doesn't start a session when two-factor is on" do
    assert_no_difference -> { Session.count } do
      submit_password
    end
    assert_redirected_to new_session_two_factor_path
    assert cookies[:session_id].blank?

    get settings_sessions_path
    assert_redirected_to new_session_path
  end

  test "a wrong password never reaches the challenge" do
    post session_path, params: { email_address: @user.email_address, password: wrong_password }
    assert_redirected_to new_session_path

    get new_session_two_factor_path
    assert_redirected_to new_session_path
  end

  test "the challenge page asks for a code" do
    submit_password
    follow_redirect!

    assert_response :success
    assert_select "h1", "Enter your authentication code"
    assert_select "label", "Authentication or recovery code"
    assert_select "form[action=?][method=post]", session_two_factor_path
  end

  test "a valid TOTP code completes sign-in" do
    submit_password

    assert_difference -> { @user.sessions.count }, 1 do
      post session_two_factor_path, params: { code: totp_code(@secret) }
    end
    assert_redirected_to root_path

    get settings_sessions_path
    assert_response :success
  end

  test "sign-in returns to the page originally requested" do
    get settings_sessions_path
    assert_redirected_to new_session_path

    submit_password
    post session_two_factor_path, params: { code: totp_code(@secret) }
    assert_redirected_to settings_sessions_url
  end

  test "an unused recovery code completes sign-in once; a used one doesn't" do
    submit_password
    post session_two_factor_path, params: { code: @recovery_codes.first.upcase }
    assert_redirected_to root_path
    assert_equal 9, @user.recovery_codes.unused.count

    delete session_path
    submit_password
    assert_no_difference -> { Session.count } do
      post session_two_factor_path, params: { code: @recovery_codes.first }
    end
    assert_response :unprocessable_entity
    assert_match "That code didn&#39;t match", response.body
  end

  test "a wrong code re-renders with 422 and keeps the challenge open" do
    submit_password

    [ wrong_totp_code(@secret), "", "aaaaa-aaaaa", totp_code(@secret, at: 5.minutes.ago) ].each do |code|
      post session_two_factor_path, params: { code: code }
      assert_response :unprocessable_entity
      assert_select "label", "Authentication or recovery code"
    end
    assert_equal 0, Session.count

    post session_two_factor_path, params: { code: totp_code(@secret) }
    assert_redirected_to root_path
  end

  test "the challenge is cleared after success" do
    submit_password
    post session_two_factor_path, params: { code: totp_code(@secret) }
    delete session_path

    get new_session_two_factor_path
    assert_redirected_to new_session_path
    post session_two_factor_path, params: { code: totp_code(@secret) }
    assert_redirected_to new_session_path
  end

  test "an expired challenge sends the user back to sign in" do
    submit_password
    travel 5.minutes + 1.second

    assert_no_difference -> { Session.count } do
      post session_two_factor_path, params: { code: totp_code(@secret) }
    end
    assert_redirected_to new_session_path
    follow_redirect!
    assert_match "Your sign-in timed out", response.body

    travel_back
    post session_two_factor_path, params: { code: totp_code(@secret) }
    assert_redirected_to new_session_path, "the expired value was cleared"
  end

  test "without a pending challenge both actions send the user to sign in" do
    get new_session_two_factor_path
    assert_redirected_to new_session_path

    post session_two_factor_path, params: { code: totp_code(@secret) }
    assert_redirected_to new_session_path
    assert_equal 0, Session.count
  end

  test "turning two-factor off mid-challenge invalidates it" do
    submit_password
    @user.disable_two_factor!

    post session_two_factor_path, params: { code: totp_code(@secret) }
    assert_redirected_to new_session_path
    assert_equal 0, Session.count
  end

  test "users without two-factor sign in exactly as before" do
    other = users(:two)
    assert_difference -> { other.sessions.count }, 1 do
      post session_path, params: { email_address: other.email_address, password: valid_password }
    end
    assert_redirected_to root_path
  end

  test "JSON sign-in reports that a code is required without a session" do
    assert_no_difference -> { Session.count } do
      post session_path(format: :json), params: { email_address: @user.email_address, password: valid_password }
    end
    assert_response :unauthorized
    assert_equal "Two-factor code required.", response.parsed_body["error"]
  end

  test "rate limits attempts per pending user" do
    submit_password
    10.times { |i| post session_two_factor_path, params: { code: wrong_totp_code(@secret) }, headers: { "REMOTE_ADDR" => "10.0.0.#{i + 1}" } }

    post session_two_factor_path, params: { code: totp_code(@secret) }, headers: { "REMOTE_ADDR" => "10.0.1.1" }
    assert_response :too_many_requests
    assert_match "Too many attempts", response.body
    assert_equal 0, Session.count
  end

  test "rate limits attempts per IP across users" do
    other = users(:two)
    other_secret = User.generate_otp_secret
    enable_two_factor_for(other, other_secret)
    ip = { "REMOTE_ADDR" => "10.0.2.1" }

    submit_password
    5.times { post session_two_factor_path, params: { code: wrong_totp_code(@secret) }, headers: ip }
    reset!
    post session_path, params: { email_address: other.email_address, password: valid_password }
    5.times { post session_two_factor_path, params: { code: wrong_totp_code(other_secret) }, headers: ip }

    post session_two_factor_path, params: { code: totp_code(other_secret) }, headers: ip
    assert_response :too_many_requests
    assert_equal 0, Session.count
  end

  private
    def submit_password
      post session_path, params: { email_address: @user.email_address, password: valid_password }
    end
end
