require "test_helper"

# PruneStaleRecordsJob deletes rows past their cut-off and keeps recent ones.
class PruneStaleRecordsJobTest < ActiveSupport::TestCase
  setup do
    @staff = User.create!(email_address: "staff@example.com", password: valid_password)
    @staff.update!(staff: true)
  end

  def invitation(email, expires_at:, accepted_at: nil)
    accounts(:acme).invitations.create!(email_address: email, invited_by: users(:one))
      .tap { |inv| inv.update_columns(expires_at: expires_at, accepted_at: accepted_at) }
  end

  def token(name, revoked_at: nil, expires_at: nil)
    token, = ApiToken.generate(user: users(:one), name: name)
    token.update_columns(revoked_at: revoked_at, expires_at: expires_at)
    token
  end

  def notification(created_at:, read_at: nil)
    RoleChangedNotifier.notify(account: accounts(:acme), recipient: users(:one), role: "admin").notifications.sole
      .tap { |n| n.update_columns(created_at: created_at, read_at: read_at) }
  end

  def stripe_event(processed_at:)
    StripeEvent.create!(stripe_event_id: "evt_test_#{SecureRandom.alphanumeric(14)}", event_type: "invoice.paid",
      stripe_created_at: Time.current, processed_at: processed_at)
  end

  def impersonation(expires_at:, impersonator: @staff)
    users(:two).sessions.create!(impersonator: impersonator, impersonation_expires_at: expires_at,
      user_agent: "test", ip_address: "127.0.0.1")
  end

  test "deletes invitations expired or accepted more than 30 days ago and keeps the rest" do
    old_expired = invitation("a@example.com", expires_at: 31.days.ago)
    old_accepted = invitation("b@example.com", expires_at: 40.days.ago, accepted_at: 45.days.ago)
    recently_expired = invitation("c@example.com", expires_at: 10.days.ago)
    recently_accepted = invitation("d@example.com", expires_at: 2.days.from_now, accepted_at: 5.days.ago)
    pending = invitation("e@example.com", expires_at: 5.days.from_now)

    assert_equal 2, PruneStaleRecordsJob.perform_now[:invitations]

    assert_not AccountInvitation.exists?(old_expired.id)
    assert_not AccountInvitation.exists?(old_accepted.id)
    [ recently_expired, recently_accepted, pending ].each { |inv| assert AccountInvitation.exists?(inv.id) }
  end

  test "deletes API tokens revoked or expired more than 90 days ago and keeps the rest" do
    old_revoked = token("old revoked", revoked_at: 91.days.ago)
    old_expired = token("old expired", expires_at: 100.days.ago)
    recent_revoked = token("recent revoked", revoked_at: 30.days.ago)
    recent_expired = token("recent expired", expires_at: 60.days.ago)
    active = token("active", expires_at: 30.days.from_now)

    assert_equal 2, PruneStaleRecordsJob.perform_now[:api_tokens]

    assert_not ApiToken.exists?(old_revoked.id)
    assert_not ApiToken.exists?(old_expired.id)
    [ recent_revoked, recent_expired, active, api_tokens(:one_active) ].each { |t| assert ApiToken.exists?(t.id) }
  end

  test "deletes read notifications older than 90 days, then their empty events, and keeps unread or recent ones" do
    old_read = notification(created_at: 91.days.ago, read_at: 80.days.ago)
    old_read.event.update_columns(created_at: 91.days.ago)
    old_unread = notification(created_at: 120.days.ago)
    recent_read = notification(created_at: 10.days.ago, read_at: 9.days.ago)

    counts = PruneStaleRecordsJob.perform_now

    assert_equal 1, counts[:notifications]
    assert_equal 1, counts[:notification_events]
    assert_not Noticed::Notification.exists?(old_read.id)
    assert_not Noticed::Event.exists?(old_read.event_id)
    assert Noticed::Notification.exists?(old_unread.id)
    assert Noticed::Notification.exists?(recent_read.id)
  end

  test "deletes Stripe events processed more than 90 days ago and keeps recent and pending ones" do
    old = stripe_event(processed_at: 91.days.ago)
    recent = stripe_event(processed_at: 10.days.ago)
    pending = stripe_event(processed_at: nil)

    assert_equal 1, PruneStaleRecordsJob.perform_now[:stripe_events]

    assert_not StripeEvent.exists?(old.id)
    assert StripeEvent.exists?(recent.id)
    assert StripeEvent.exists?(pending.id)
  end

  test "ends impersonations that expired more than a day ago and logs each one" do
    abandoned = impersonation(expires_at: 2.days.ago)
    recently_expired = impersonation(expires_at: 2.hours.ago)
    running = impersonation(expires_at: 10.minutes.from_now)
    own_session = users(:two).sessions.create!(user_agent: "test", ip_address: "127.0.0.1")

    assert_difference -> { StaffAuditEvent.count }, 1 do
      assert_equal 1, PruneStaleRecordsJob.perform_now[:impersonations]
    end

    assert_not Session.exists?(abandoned.id)
    [ recently_expired, running, own_session ].each { |s| assert Session.exists?(s.id) }

    event = StaffAuditEvent.order(:id).last
    assert_equal "impersonation.expired", event.action
    assert_equal @staff, event.staff_user
    assert_equal users(:two), event.target
    assert_equal "two@example.com", event.metadata["impersonated_email"]
  end

  test "an abandoned impersonation whose impersonator lost the staff flag is ended without a log entry" do
    former = User.create!(email_address: "former@example.com", password: valid_password)
    former.update!(staff: true)
    abandoned = impersonation(expires_at: 3.days.ago, impersonator: former)
    former.update!(staff: false)

    assert_no_difference -> { StaffAuditEvent.count } do
      PruneStaleRecordsJob.perform_now
    end
    assert_not Session.exists?(abandoned.id)
  end

  test "a second run changes nothing" do
    invitation("a@example.com", expires_at: 31.days.ago)
    token("old", revoked_at: 91.days.ago)
    notification(created_at: 91.days.ago, read_at: 91.days.ago).event.update_columns(created_at: 91.days.ago)
    stripe_event(processed_at: 91.days.ago)
    impersonation(expires_at: 2.days.ago)
    PruneStaleRecordsJob.perform_now

    tables = [ AccountInvitation, ApiToken, Noticed::Notification, Noticed::Event, StripeEvent, Session, StaffAuditEvent ]
    assert_no_difference tables.map { |model| -> { model.count } } do
      counts = PruneStaleRecordsJob.perform_now
      assert counts.values.all?(&:zero?), "expected nothing pruned, got #{counts}"
    end
  end
end
