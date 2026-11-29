require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
  end

  test "generate returns a jsp_ token and stores only its SHA-256 digest" do
    token, plain = ApiToken.generate(user: @user, name: "CI")

    assert token.persisted?
    assert plain.start_with?("jsp_")
    assert_operator plain.length, :>=, "jsp_".length + 43
    assert_equal OpenSSL::Digest::SHA256.hexdigest(plain), token.token_digest
    assert_not_includes ApiToken.find(token.id).attributes.values.map(&:to_s), plain
  end

  test "every token is different" do
    plains = Array.new(5) { ApiToken.generate(user: @user, name: "CI").last }
    assert_equal 5, plains.uniq.size
  end

  test "generate without a name doesn't save or return a token" do
    token, plain = ApiToken.generate(user: @user, name: "")

    assert_nil plain
    assert_not token.persisted?
    assert token.errors[:name].any?
  end

  test "authenticate finds an active token" do
    token, plain = ApiToken.generate(user: @user, name: "CI")
    assert_equal token, ApiToken.authenticate(plain)
  end

  test "authenticate rejects unknown, malformed and blank values" do
    ApiToken.generate(user: @user, name: "CI")

    assert_nil ApiToken.authenticate("jsp_#{SecureRandom.urlsafe_base64(32)}")
    assert_nil ApiToken.authenticate(SecureRandom.urlsafe_base64(32))
    assert_nil ApiToken.authenticate("")
    assert_nil ApiToken.authenticate(nil)
  end

  test "authenticate doesn't accept the stored digest itself" do
    token, _plain = ApiToken.generate(user: @user, name: "CI")
    assert_nil ApiToken.authenticate(token.token_digest)
    assert_nil ApiToken.authenticate("jsp_#{token.token_digest}")
  end

  test "a revoked token no longer authenticates" do
    token, plain = ApiToken.generate(user: @user, name: "CI")
    token.revoke!

    assert token.revoked?
    assert_equal "Revoked", token.status
    assert_nil ApiToken.authenticate(plain)
  end

  test "revoking twice keeps the first revocation time" do
    token, _plain = ApiToken.generate(user: @user, name: "CI")
    token.revoke!
    first = token.revoked_at

    travel 1.hour
    token.revoke!
    assert_equal first, token.reload.revoked_at
  end

  test "an expired token no longer authenticates" do
    token, plain = ApiToken.generate(user: @user, name: "CI", expires_in: 30.days)
    assert_equal token, ApiToken.authenticate(plain)

    travel 31.days
    assert token.expired?
    assert_equal "Expired", token.status
    assert_nil ApiToken.authenticate(plain)
  end

  test "a token without expiry keeps working" do
    token, plain = ApiToken.generate(user: @user, name: "CI")
    travel 5.years
    assert_equal token, ApiToken.authenticate(plain)
  end

  test "a soft-deleted user's token never authenticates" do
    _token, plain = ApiToken.generate(user: @user, name: "CI")
    @user.update_column(:deleted_at, Time.current)

    assert_nil ApiToken.authenticate(plain)
  end

  test "soft deleting a user revokes their tokens" do
    token, plain = ApiToken.generate(user: @user, name: "CI")
    @user.soft_delete!

    assert token.reload.revoked?
    assert_nil ApiToken.authenticate(plain)
  end

  test "caps the number of active tokens per user" do
    ApiToken::MAX_ACTIVE_PER_USER.times { |i| ApiToken.generate(user: users(:two), name: "t#{i}") }
    # users(:two) already has one fixture token, so the cap is reached.
    token, plain = ApiToken.generate(user: users(:two), name: "one more")

    assert_nil plain
    assert_match "at most", token.errors.full_messages.to_sentence
  end

  test "record_use! writes last_used_at at most once a minute" do
    token, _plain = ApiToken.generate(user: @user, name: "CI")
    token.record_use!
    first = token.reload.last_used_at
    assert first

    travel 30.seconds
    token.record_use!
    assert_equal first, token.reload.last_used_at

    travel 2.minutes
    token.record_use!
    assert_operator token.reload.last_used_at, :>, first
  end
end
