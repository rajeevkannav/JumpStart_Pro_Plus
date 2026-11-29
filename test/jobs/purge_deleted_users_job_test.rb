require "test_helper"

# PurgeDeletedUsersJob anonymises users soft deleted more than 30 days ago
# and deletes everything that could sign them in or identify them, while
# keeping billing records and leaving everyone else alone.
class PurgeDeletedUsersJobTest < ActiveSupport::TestCase
  # A user with something in every table the purge clears, plus a charge on
  # their personal account, soft deleted +deleted_ago+ ago.
  def deleted_user_with_data(email, deleted_ago:)
    user = User.create!(email_address: email, password: valid_password,
      notification_preferences: { "role_changed" => false })
    accounts(:acme).account_users.create!(user: user, role: "member")
    enable_two_factor_for(user)
    user.sessions.create!(user_agent: "test", ip_address: "127.0.0.1")
    ApiToken.generate(user: user, name: "script")
    user.connected_accounts.create!(provider: "github", uid: SecureRandom.hex(4), email: email)
    RoleChangedNotifier.notify(account: accounts(:acme), recipient: user, role: "admin")
    charge_with_fake_processor(user.personal_account)
    user.update_columns(deleted_at: deleted_ago.ago, email_address: "deleted-#{user.id}@invalid")
    user.reload
  end

  test "anonymises users deleted more than 30 days ago and deletes their personal data" do
    user = deleted_user_with_data("gone@example.com", deleted_ago: 31.days)
    assert user.recovery_codes.exists?
    assert user.notifications.exists?

    assert_equal 1, PurgeDeletedUsersJob.perform_now

    user.reload
    assert_equal "deleted-#{user.id}@deleted.invalid", user.email_address
    assert user.purged?
    assert_nil user.password_digest
    assert_nil user.otp_secret
    assert_nil user.otp_enabled_at
    assert_equal({}, user.notification_preferences)
    assert_equal 0, user.sessions.count
    assert_equal 0, user.api_tokens.count
    assert_equal 0, user.connected_accounts.count
    assert_equal 0, user.recovery_codes.count
    assert_equal 0, user.notifications.count
    assert_equal user.email_address, user.personal_account.name
  end

  test "keeps billing records, accounts and memberships of purged users" do
    user = deleted_user_with_data("payer@example.com", deleted_ago: 45.days)
    account = user.personal_account
    customer_ids = Pay::Customer.where(owner: account).pluck(:id)
    charge_ids = Pay::Charge.where(customer_id: customer_ids).pluck(:id)
    assert_not_empty charge_ids

    PurgeDeletedUsersJob.perform_now

    assert_equal customer_ids, Pay::Customer.where(owner: account).pluck(:id)
    assert_equal charge_ids.sort, Pay::Charge.where(customer_id: customer_ids).pluck(:id).sort
    assert Account.exists?(account.id)
    assert accounts(:acme).account_users.exists?(user: user)
  end

  test "keeps recently deleted users and active users untouched" do
    recent = deleted_user_with_data("recent@example.com", deleted_ago: 29.days)
    active = users(:one)
    active_token, = ApiToken.generate(user: active, name: "ci")

    assert_equal 0, PurgeDeletedUsersJob.perform_now

    recent.reload
    assert_equal "deleted-#{recent.id}@invalid", recent.email_address
    assert recent.password_digest.present?
    assert recent.two_factor_enabled?
    assert recent.recovery_codes.exists?
    assert recent.notifications.exists?

    active.reload
    assert_equal "one@example.com", active.email_address
    assert active.authenticate(valid_password)
    assert ApiToken.exists?(active_token.id)
    assert active.connected_accounts.exists?
  end

  test "a second run changes nothing" do
    user = deleted_user_with_data("twice@example.com", deleted_ago: 60.days)
    PurgeDeletedUsersJob.perform_now
    snapshot = User.order(:id).pluck(:id, :email_address, :updated_at)

    tables = [ Session, ApiToken, ConnectedAccount, RecoveryCode, Noticed::Notification, Pay::Customer, Pay::Charge ]
    assert_no_difference tables.map { |model| -> { model.count } } do
      assert_equal 0, PurgeDeletedUsersJob.perform_now
    end
    assert_equal snapshot, User.order(:id).pluck(:id, :email_address, :updated_at)
    assert user.reload.purged?
  end

  test "an active user can't be purged directly" do
    assert_raises(ArgumentError) { users(:one).purge! }
  end
end
