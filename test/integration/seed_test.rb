require "test_helper"

class SeedTest < ActionDispatch::IntegrationTest
  DEMO_EMAIL = "demo@example.com".freeze
  MEMBER_EMAILS = %w[ demo-member-1@example.com demo-member-2@example.com ].freeze
  ENV_KEYS = %w[ DEMO_EMAIL DEMO_PASSWORD DEMO_STAFF ].freeze

  setup do
    @original_env = ENV_KEYS.index_with { |key| ENV[key] }
    ENV.delete("DEMO_STAFF")
  end

  teardown do
    @original_env.each { |key, value| ENV[key] = value }
  end

  test "the demo user is not staff unless DEMO_STAFF=true" do
    set_demo_env
    run_seeds
    assert_not User.find_by!(email_address: DEMO_EMAIL).staff?

    ENV["DEMO_STAFF"] = "yes"
    run_seeds
    assert_not User.find_by!(email_address: DEMO_EMAIL).staff?

    ENV["DEMO_STAFF"] = "true"
    run_seeds
    assert User.find_by!(email_address: DEMO_EMAIL).staff?
  end

  test "seeds the demo user, a team they own, two members, an invitation and an announcement" do
    set_demo_env
    run_seeds

    user = User.find_by!(email_address: DEMO_EMAIL)
    assert user.authenticate(valid_password)
    assert user.email_confirmed?
    assert user.personal_account.owner?(user)

    team = user.owned_accounts.find_by!(personal: false, name: "Demo Team")
    assert_equal "owner", team.role_for(user)
    assert_equal "admin", team.role_for(User.find_by!(email_address: MEMBER_EMAILS.first))
    assert_equal "member", team.role_for(User.find_by!(email_address: MEMBER_EMAILS.second))
    assert_equal 1, team.invitations.pending.count
    assert_equal 1, Announcement.published.where(title: "Welcome to the JumpStart Pro Plus demo").count
  end

  test "running the seeds twice creates nothing new" do
    set_demo_env
    run_seeds
    before = record_counts

    output = run_seeds

    assert_equal before, record_counts
    assert_no_match(/password/i, output)
  end

  test "reseeding never resets a demo member's password but does reset the demo user's" do
    set_demo_env
    run_seeds
    member = User.find_by!(email_address: MEMBER_EMAILS.first)
    member.update!(password: new_password, password_confirmation: new_password)

    ENV["DEMO_PASSWORD"] = wrong_password
    run_seeds

    assert member.reload.authenticate(new_password)
    assert User.find_by!(email_address: DEMO_EMAIL).authenticate(wrong_password)
  end

  test "an expired demo invitation is renewed rather than duplicated" do
    set_demo_env
    run_seeds
    team = Account.find_by!(name: "Demo Team", personal: false)
    team.invitations.update_all(expires_at: 1.day.ago)

    assert_no_difference -> { AccountInvitation.count } do
      run_seeds
    end
    assert_equal 1, team.invitations.pending.count
  end

  test "seeds nothing when the demo variables are missing" do
    ENV.delete("DEMO_EMAIL")
    ENV.delete("DEMO_PASSWORD")
    before = record_counts

    run_seeds

    assert_equal before, record_counts
    assert_nil User.find_by(email_address: DEMO_EMAIL)
  end

  test "seeds nothing when only one demo variable is set" do
    ENV["DEMO_EMAIL"] = DEMO_EMAIL
    ENV.delete("DEMO_PASSWORD")
    before = record_counts

    run_seeds

    assert_equal before, record_counts
  end

  private
    def set_demo_env
      ENV["DEMO_EMAIL"] = DEMO_EMAIL
      ENV["DEMO_PASSWORD"] = valid_password
    end

    def run_seeds
      out, _err = capture_io { load Rails.root.join("db/seeds.rb") }
      out
    end

    def record_counts
      [ User, Account, AccountUser, AccountInvitation, Announcement ].index_with(&:count)
    end
end
