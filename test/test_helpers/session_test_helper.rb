module SessionTestHelper
  # Signs in like a browser would: password first, then (for users with
  # two-factor on) a current TOTP code at the challenge.
  def sign_in_as(user)
    post session_url, params: { email_address: user.email_address, password: valid_password }

    user.reload
    return unless user.two_factor_enabled?

    post session_two_factor_url, params: { code: ROTP::TOTP.new(user.otp_secret).now }
  end
end
