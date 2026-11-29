require "test_helper"

class StaffAuditEventTest < ActiveSupport::TestCase
  FakeRequest = Struct.new(:remote_ip)

  setup do
    @staff = users(:one)
    @staff.update!(staff: true)
    @event = StaffAuditEvent.record!(staff: @staff, action: "announcement.create",
      target: announcements(:draft), metadata: { title: "Secret upcoming feature" }, request: FakeRequest.new("203.0.113.7"))
  end

  test "record! stores the staff user, action, target, metadata and IP" do
    @event.reload
    assert_equal @staff, @event.staff_user
    assert_equal "announcement.create", @event.action
    assert_equal announcements(:draft), @event.target
    assert_equal({ "title" => "Secret upcoming feature" }, @event.metadata)
    assert_equal "203.0.113.7", @event.ip_address
    assert_equal "Announcement ##{announcements(:draft).id}", @event.target_label
  end

  test "record! works without a target or request" do
    event = StaffAuditEvent.record!(staff: @staff, action: "user.view", request: nil)
    assert_nil event.target_type
    assert_nil event.ip_address
    assert_equal({}, event.reload.metadata)
  end

  test "only staff can be recorded as the actor" do
    assert_raises(ActiveRecord::RecordInvalid) do
      StaffAuditEvent.record!(staff: users(:two), action: "announcement.create", request: nil)
    end
  end

  test "actions must look like resource.verb" do
    assert_raises(ActiveRecord::RecordInvalid) do
      StaffAuditEvent.record!(staff: @staff, action: "Drop Table", request: nil)
    end
  end

  test "a saved event is read-only" do
    assert @event.readonly?
    assert_raises(ActiveRecord::ReadOnlyRecord) { @event.update!(action: "announcement.update") }
    assert_raises(ActiveRecord::ReadOnlyRecord) { @event.update_column(:action, "announcement.update") }
    assert_raises(ActiveRecord::ReadOnlyRecord) { @event.touch }
    assert_equal "announcement.create", @event.reload.action
  end

  test "a saved event can't be destroyed or deleted" do
    assert_no_difference -> { StaffAuditEvent.count } do
      assert_raises(ActiveRecord::ReadOnlyRecord) { @event.destroy }
      assert_raises(ActiveRecord::ReadOnlyRecord) { @event.destroy! }
      assert_raises(ActiveRecord::ReadOnlyRecord) { @event.delete }
    end
  end

  test "events found again are read-only too" do
    found = StaffAuditEvent.find(@event.id)
    assert_raises(ActiveRecord::ReadOnlyRecord) { found.update!(metadata: { "title" => "Rewritten" }) }
  end

  test "a staff user with audit events can't be hard-destroyed" do
    assert_raises(ActiveRecord::DeleteRestrictionError) { @staff.destroy }
    assert StaffAuditEvent.exists?(@event.id)
  end

  test "recorded_actions lists each recorded action once" do
    StaffAuditEvent.record!(staff: @staff, action: "announcement.create", request: nil)
    StaffAuditEvent.record!(staff: @staff, action: "announcement.destroy", request: nil)
    assert_equal %w[ announcement.create announcement.destroy ], StaffAuditEvent.recorded_actions
  end
end
