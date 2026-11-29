require "test_helper"

# /settings/notifications: each signed-in user reads and changes only their
# own email switches. The switches decide whether a notification is also
# emailed; the in-app notification is always created.
class NotificationSettingsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include ActionMailer::TestHelper

  setup do
    @owner = users(:one)  # owns Acme
    @other = users(:two)  # owns Globex
    @acme = accounts(:acme)
    ActionMailer::Base.deliveries.clear
  end

  def create_member(account, role)
    user = User.create!(email_address: "#{role}-#{SecureRandom.hex(4)}@example.com", password: valid_password, email_confirmed_at: Time.current)
    membership = account.account_users.create!(user: user, role: role)
    [ user, membership ]
  end

  def all_off
    NotificationPreferences::KEYS.index_with { "0" }
  end

  def emails_to(user)
    ActionMailer::Base.deliveries.select { |mail| mail.to == [ user.email_address ] }
  end

  # --- Authorization -------------------------------------------------------

  test "signed-out visitors are sent to sign in and change nothing" do
    get settings_notifications_path
    assert_redirected_to new_session_path

    patch settings_notifications_path, params: { email: all_off }
    assert_redirected_to new_session_path
    assert_equal({}, @owner.reload.notification_preferences)
  end

  test "owners, admins and members can read and change their own switches" do
    admin, = create_member(@acme, "admin")
    member, = create_member(@acme, "member")

    [ @owner, admin, member ].each do |user|
      reset!
      sign_in_as user

      get settings_notifications_path
      assert_response :success, "#{user.email_address} reads"
      assert_select "h1", "Email notifications"
      assert_select "input[type=checkbox][name='email[role_changed]'][checked]"
      assert_select "input[type=checkbox][name='email[invitation_accepted]']:not([checked])"

      patch settings_notifications_path, params: { email: all_off.merge("invitation_accepted" => "1") }
      assert_redirected_to settings_notifications_path
      follow_redirect!
      assert_select "[role=alert]", text: "Email notification settings saved."

      prefs = user.reload.email_preferences
      assert_not prefs.email?("role_changed"), "#{user.email_address} turned role changes off"
      assert prefs.email?("invitation_accepted"), "#{user.email_address} turned invitations on"
    end
  end

  test "a user can only change their own preferences, whatever ids they send" do
    sign_in_as @owner

    patch settings_notifications_path, params: { user_id: @other.id, id: @other.id, email: all_off }
    assert_redirected_to settings_notifications_path
    assert_equal({}, @other.reload.notification_preferences)
    assert_not @owner.reload.email_preferences.email?("payment_failed")

    # There is no per-user route: another user's id is a 404.
    patch "/settings/notifications/#{@other.id}", params: { email: all_off }
    assert_response :not_found
    get "/settings/notifications/#{@other.id}"
    assert_response :not_found
    assert_equal({}, @other.reload.notification_preferences)
  end

  test "the page shows only the signed-in user's own address and switches" do
    @other.update_email_preferences!("role_changed" => "0")

    sign_in_as @owner
    get settings_notifications_path
    assert_match @owner.email_address, response.body
    assert_no_match @other.email_address, response.body
    assert_select "input[name='email[role_changed]'][checked]"
  end

  test "unknown keys are not stored" do
    sign_in_as @owner
    patch settings_notifications_path, params: { email: { "staff" => "1", "role_changed" => "0" } }

    assert_not_includes @owner.reload.notification_preferences.keys, "staff"
    assert_equal false, @owner.notification_preferences["role_changed"]
  end

  test "settings and the notifications inbox link to the email settings" do
    sign_in_as @owner
    get settings_sessions_path
    assert_select "a[href=?]", settings_notifications_path, text: "Email notifications"

    get notifications_path
    assert_select "a[href=?]", settings_notifications_path
  end

  # --- Emails --------------------------------------------------------------

  test "a role change is emailed by default and stays in-app once turned off" do
    member, membership = create_member(@acme, "member")
    sign_in_as @owner
    post account_switch_path(@acme)

    perform_enqueued_jobs do
      patch account_member_role_path(membership), params: { role: "admin" }
    end
    mail = emails_to(member).sole
    assert_equal "Your role in Acme is now admin.", mail.subject
    assert_match "/settings/notifications", mail.text_part.body.to_s
    assert_equal 1, member.notifications.count

    member.update_email_preferences!("role_changed" => "0")
    ActionMailer::Base.deliveries.clear
    perform_enqueued_jobs do
      patch account_member_role_path(membership), params: { role: "member" }
    end
    assert_empty emails_to(member)
    assert_equal 2, member.notifications.count, "the in-app notification is still created"
  end

  test "an accepted invitation is emailed only after the inviter turns it on" do
    invitee = User.create!(email_address: "invitee@example.com", password: valid_password, email_confirmed_at: Time.current)
    invitation = @acme.invitations.create!(email_address: invitee.email_address, invited_by: @owner)

    sign_in_as invitee
    perform_enqueued_jobs { get invitation_acceptance_path(invitation.token) }
    assert_empty emails_to(@owner), "off by default"
    assert_equal 1, @owner.notifications.count

    @owner.update_email_preferences!("invitation_accepted" => "1")
    second = User.create!(email_address: "second@example.com", password: valid_password, email_confirmed_at: Time.current)
    invitation = @acme.invitations.create!(email_address: second.email_address, invited_by: @owner)
    reset!
    sign_in_as second
    perform_enqueued_jobs { get invitation_acceptance_path(invitation.token) }
    assert_equal "second@example.com accepted your invitation to join Acme.", emails_to(@owner).sole.subject
  end

  test "a failed payment emails the owner by default, and only that owner" do
    perform_enqueued_jobs { PaymentFailedNotifier.notify_owner(@acme, invoice_id: "in_test_1") }

    mail = emails_to(@owner).sole
    assert_match "Acme", mail.subject
    assert_empty emails_to(@other)
  end

  test "one user's switches never affect another user's emails" do
    @other.update_email_preferences!(all_off)

    perform_enqueued_jobs { PaymentFailedNotifier.notify_owner(@acme, invoice_id: "in_test_2") }
    assert_equal 1, emails_to(@owner).size

    perform_enqueued_jobs { PaymentFailedNotifier.notify_owner(accounts(:globex), invoice_id: "in_test_3") }
    assert_empty emails_to(@other)
    assert_equal 1, @other.notifications.count
  end

  test "a rolled-back change emails nobody" do
    member, = create_member(@acme, "member")

    perform_enqueued_jobs do
      ActiveRecord::Base.transaction do
        RoleChangedNotifier.notify(account: @acme, recipient: member, role: "admin")
        raise ActiveRecord::Rollback
      end
    end
    assert_empty emails_to(member)
  end
end
