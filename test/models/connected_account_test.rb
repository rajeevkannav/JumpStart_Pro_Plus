require "test_helper"

class ConnectedAccountTest < ActiveSupport::TestCase
  test "provider + uid is unique" do
    duplicate = users(:two).connected_accounts.build(provider: "github", uid: connected_accounts(:one_github).uid)
    assert_not duplicate.valid?
    assert duplicate.errors.of_kind?(:uid, :taken)
  end

  test "one connection per provider per user" do
    second = users(:one).connected_accounts.build(provider: "github", uid: "other")
    assert_not second.valid?
  end

  test "only known providers" do
    assert_not users(:one).connected_accounts.build(provider: "myspace", uid: "1").valid?
  end

  test "create_from_oauth! makes a confirmed, passwordless user with a personal account" do
    user = User.create_from_oauth!(email: " Oauth@Example.com ", provider: "github", uid: "77")

    assert_equal "oauth@example.com", user.email_address
    assert user.email_confirmed?
    assert_not user.password_set?
    assert user.personal_account.present?
    assert_nil User.authenticate_by(email_address: user.email_address, password: valid_password)
  end

  test "users signing up with email still need a password" do
    user = User.new(email_address: "pw@example.com")
    assert_not user.valid?
    assert user.errors.of_kind?(:password, :blank)
  end

  test "password confirmation and length still apply" do
    assert_not User.new(email_address: "a@example.com", password: valid_password, password_confirmation: wrong_password).valid?
    assert_not User.new(email_address: "b@example.com", password: short_password).valid?
    assert_not User.new(email_address: "c@example.com", password: valid_password * 5).valid?
  end

  test "can_disconnect? keeps the last way to sign in" do
    user = User.create_from_oauth!(email: "last@example.com", provider: "github", uid: "88")
    github = user.connected_accounts.sole
    assert_not user.can_disconnect?(github)

    google = user.connected_accounts.create!(provider: "google_oauth2", uid: "89")
    assert user.can_disconnect?(github)
    assert user.can_disconnect?(google)

    assert users(:one).can_disconnect?(connected_accounts(:one_github)), "users with a password always can"
  end

  test "a passwordless user can set a password through reset" do
    user = User.create_from_oauth!(email: "reset@example.com", provider: "github", uid: "90")
    token = user.generate_token_for(:password_reset)

    assert_equal user, User.find_by_token_for(:password_reset, token)
    user.update!(password: valid_password, password_confirmation: valid_password)
    assert user.password_set?
    assert_nil User.find_by_token_for(:password_reset, token), "token is spent once the password changes"
  end

  test "verified_email reads only provider-verified addresses" do
    github = OmniAuth::AuthHash.new(provider: "github", uid: "1", info: { email: "a@example.com" },
      extra: { all_emails: [ { email: "a@example.com", primary: true, verified: false }, { email: "b@example.com", primary: false, verified: true } ] })
    assert_equal "b@example.com", OauthProviders.verified_email(github)

    google = OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "2", info: { email: "g@example.com" }, extra: { raw_info: { email_verified: false } })
    assert_nil OauthProviders.verified_email(google)
  end

  test "soft-deleting a user removes their connections" do
    connection_id = connected_accounts(:one_github).id
    users(:one).soft_delete!
    assert_not ConnectedAccount.exists?(connection_id)
  end
end
