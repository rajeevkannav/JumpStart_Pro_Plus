require "test_helper"

# /staff/announcements is for users with the global staff flag only. Everyone
# else, signed in or not, gets a 404 on every action and nothing changes.
class Staff::AnnouncementsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @staff = User.create!(email_address: "staff@example.com", password: valid_password)
    @staff.update!(staff: true)
    @draft = announcements(:draft)
  end

  def valid_params
    { announcement: { title: "Dark launch", body: "Body text", kind: "new", published_at: "" } }
  end

  def assert_every_action_not_found
    get staff_announcements_path
    assert_response :not_found
    get new_staff_announcement_path
    assert_response :not_found
    get edit_staff_announcement_path(@draft)
    assert_response :not_found
    # A missing id looks exactly like an existing one.
    get edit_staff_announcement_path(id: 0)
    assert_response :not_found

    assert_no_difference -> { Announcement.count } do
      post staff_announcements_path, params: valid_params
      assert_response :not_found
      delete staff_announcement_path(@draft)
      assert_response :not_found
    end

    patch staff_announcement_path(@draft), params: { announcement: { title: "Hijacked" } }
    assert_response :not_found
    assert_equal "Secret upcoming feature", @draft.reload.title
  end

  test "signed-out visitors get a 404 on every action" do
    assert_every_action_not_found
  end

  test "signed-in non-staff get a 404 on every action" do
    sign_in_as users(:one)
    assert_every_action_not_found
  end

  test "account owners and admins who aren't staff get a 404 on every action" do
    admin = User.create!(email_address: "admin@example.com", password: valid_password)
    accounts(:acme).account_users.create!(user: admin, role: "admin")

    sign_in_as admin
    post account_switch_path(accounts(:acme))
    assert_every_action_not_found
  end

  test "a staff user who was soft-deleted gets a 404" do
    sign_in_as @staff
    @staff.update_column(:deleted_at, Time.current)
    assert_every_action_not_found
  end

  test "staff list drafts, scheduled and published announcements" do
    sign_in_as @staff
    get staff_announcements_path
    assert_response :success
    assert_select "h1", "Announcements"
    assert_select "##{dom_id(@draft)}", text: /Secret upcoming feature.*Draft/m
    assert_select "##{dom_id(announcements(:scheduled))}", text: /Scheduled for/
    assert_select "##{dom_id(announcements(:launched))}", text: /Published/
  end

  test "staff create a draft" do
    sign_in_as @staff
    get new_staff_announcement_path
    assert_response :success

    assert_difference -> { Announcement.count }, 1 do
      post staff_announcements_path, params: valid_params
    end
    assert_redirected_to staff_announcements_path
    created = Announcement.order(:id).last
    assert_equal "Dark launch", created.title
    assert_nil created.published_at
  end

  test "staff publish an announcement" do
    sign_in_as @staff
    published_at = 1.minute.ago.change(sec: 0)
    post staff_announcements_path, params: { announcement: valid_params[:announcement].merge(published_at: published_at.iso8601) }
    assert_redirected_to staff_announcements_path
    assert_equal published_at, Announcement.order(:id).last.published_at
  end

  test "invalid announcements re-render the form with errors" do
    sign_in_as @staff
    assert_no_difference -> { Announcement.count } do
      post staff_announcements_path, params: { announcement: { title: "", body: "", kind: "rumour" } }
    end
    assert_response :unprocessable_entity
    assert_select "#error_explanation", text: /Title can't be blank/
  end

  test "staff edit and update an announcement" do
    sign_in_as @staff
    get edit_staff_announcement_path(@draft)
    assert_response :success
    assert_select "input[name=?][value=?]", "announcement[title]", @draft.title

    patch staff_announcement_path(@draft), params: { announcement: { title: "Now public", published_at: Time.current.iso8601 } }
    assert_redirected_to staff_announcements_path
    @draft.reload
    assert_equal "Now public", @draft.title
    assert @draft.published?
  end

  test "an invalid update re-renders the form" do
    sign_in_as @staff
    patch staff_announcement_path(@draft), params: { announcement: { title: "" } }
    assert_response :unprocessable_entity
    assert_equal "Secret upcoming feature", @draft.reload.title
  end

  test "staff delete an announcement" do
    sign_in_as @staff
    assert_difference -> { Announcement.count }, -1 do
      delete staff_announcement_path(@draft)
    end
    assert_redirected_to staff_announcements_path
  end

  test "creating an announcement records an audit event" do
    sign_in_as @staff
    assert_difference -> { StaffAuditEvent.count }, 1 do
      post staff_announcements_path, params: valid_params
    end
    event = StaffAuditEvent.newest_first.first
    assert_equal "announcement.create", event.action
    assert_equal @staff, event.staff_user
    assert_equal Announcement.order(:id).last, event.target
    assert_equal "Dark launch", event.metadata["title"]
    assert_equal "127.0.0.1", event.ip_address
  end

  test "updating an announcement records the changed fields" do
    sign_in_as @staff
    assert_difference -> { StaffAuditEvent.count }, 1 do
      patch staff_announcement_path(@draft), params: { announcement: { title: "Now public" } }
    end
    event = StaffAuditEvent.newest_first.first
    assert_equal "announcement.update", event.action
    assert_equal @draft, event.target
    assert_equal [ "title" ], event.metadata["changed"]
  end

  test "deleting an announcement records an audit event that outlives it" do
    sign_in_as @staff
    assert_difference -> { StaffAuditEvent.count }, 1 do
      delete staff_announcement_path(@draft)
    end
    event = StaffAuditEvent.newest_first.first
    assert_equal "announcement.destroy", event.action
    assert_equal [ "Announcement", @draft.id ], [ event.target_type, event.target_id ]
    assert_equal "Secret upcoming feature", event.metadata["title"]
  end

  test "failed changes and non-staff attempts record nothing" do
    assert_no_difference -> { StaffAuditEvent.count } do
      post staff_announcements_path, params: valid_params
      sign_in_as users(:one)
      delete staff_announcement_path(@draft)
      sign_in_as @staff
      post staff_announcements_path, params: { announcement: { title: "" } }
      patch staff_announcement_path(@draft), params: { announcement: { title: "" } }
    end
  end

  test "staff dashboard links to announcements" do
    sign_in_as @staff
    get staff_dashboard_path
    assert_select "a[href=?]", staff_announcements_path, text: "Manage announcements"
  end
end
