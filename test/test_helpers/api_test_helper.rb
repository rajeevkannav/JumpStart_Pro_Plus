# Helpers for /api/v1 integration tests. Plain tokens are generated at run
# time (never literals), so nothing secret-looking is in the test suite.
module ApiTestHelper
  # A working plain token for +user+.
  def api_token_for(user, expires_in: nil)
    token, plain = ApiToken.generate(user: user, name: "Test token #{SecureRandom.hex(4)}", expires_in: expires_in)
    raise "token not saved: #{token.errors.full_messages.to_sentence}" unless plain

    plain
  end

  def bearer(plain)
    { "Authorization" => "Bearer #{plain}" }
  end

  def json_body
    JSON.parse(response.body)
  end
end
