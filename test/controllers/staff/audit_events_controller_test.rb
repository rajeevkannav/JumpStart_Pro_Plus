require "test_helper"

# /staff/audit lists the append-only staff audit log, for staff only.
class Staff::AuditEventsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @staff = User.create!(email_address: "staff@example.com", password: valid_password)
    @staff.update!(staff: true)
  end

  def record(action, at:, **options)
    travel_to(at) { StaffAuditEvent.record!(staff: @staff, action: action, request: nil, **options) }
  end

  test "signed-out visitors get a 404" do
    get staff_audit_events_path
    assert_response :not_found
  end

  test "signed-in non-staff get a 404" do
    record("announcement.create", at: 1.hour.ago)
    sign_in_as users(:one)
    get staff_audit_events_path
    assert_response :not_found
    get staff_audit_events_path(filter_action: "announcement.create")
    assert_response :not_found
  end

  test "a staff user who was soft-deleted gets a 404" do
    sign_in_as @staff
    @staff.update_column(:deleted_at, Time.current)
    get staff_audit_events_path
    assert_response :not_found
  end

  test "staff see events newest first with who, what and metadata" do
    older = record("announcement.create", at: 2.hours.ago, target: announcements(:draft), metadata: { title: "First <b>title</b>" })
    newer = record("announcement.destroy", at: 1.hour.ago, metadata: { title: "Gone" })
    sign_in_as @staff

    get staff_audit_events_path
    assert_response :success
    assert_select "h1", "Audit log"
    ids = css_select("li[id^=staff_audit_event_]").map { |li| li["id"] }
    assert_equal [ dom_id(newer), dom_id(older) ], ids
    assert_select "##{dom_id(older)}", text: /announcement\.create.*Announcement ##{announcements(:draft).id}.*staff@example\.com.*First <b>title<\/b>/m
    # Metadata is escaped, never rendered as HTML.
    assert_select "##{dom_id(older)} b", count: 0
  end

  test "staff filter by action" do
    created = record("announcement.create", at: 2.hours.ago)
    destroyed = record("announcement.destroy", at: 1.hour.ago)
    sign_in_as @staff

    get staff_audit_events_path(filter_action: "announcement.create")
    assert_response :success
    assert_select "##{dom_id(created)}"
    assert_select "##{dom_id(destroyed)}", count: 0
    assert_select "select[name=filter_action] option[selected][value=?]", "announcement.create"
  end

  test "an unknown action filter shows every event" do
    created = record("announcement.create", at: 1.hour.ago)
    sign_in_as @staff
    get staff_audit_events_path(filter_action: "nonsense' OR 1=1")
    assert_response :success
    assert_select "##{dom_id(created)}"
  end

  test "events are paginated 50 per page" do
    55.times { |i| record("announcement.update", at: (100 - i).minutes.ago) }
    sign_in_as @staff

    get staff_audit_events_path
    assert_equal 50, css_select("li[id^=staff_audit_event_]").size
    assert_select "a[rel=next][href=?]", staff_audit_events_path(page: 2)

    get staff_audit_events_path(page: 2)
    assert_equal 5, css_select("li[id^=staff_audit_event_]").size
    assert_select "a[rel=next]", count: 0
  end

  test "the staff dashboard links to users and the audit log" do
    sign_in_as @staff
    get staff_dashboard_path
    assert_select "a[href=?]", staff_users_path, text: "Users"
    assert_select "a[href=?]", staff_audit_events_path, text: "Audit log"
  end
end
