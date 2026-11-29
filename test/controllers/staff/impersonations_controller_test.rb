require "test_helper"

# Staff impersonation: starting (POST /staff/users/:user_id/impersonation),
# stopping (DELETE /impersonation), expiry, refusals, the banner, the audit
# log, and that nothing sudo-protected is reachable while impersonating.
class Staff::ImpersonationsControllerTest < ActionDispatch::IntegrationTest
  include OmniauthTestHelper

  setup do
    @staff = User.create!(email_address: "staff@example.com", password: valid_password, email_confirmed_at: Time.current)
    @staff.update!(staff: true)
    @user = users(:one)
  end

  def impersonate(user = @user)
    sign_in_as @staff
    @staff_session = @staff.sessions.order(:id).last
    post staff_user_impersonation_path(user)
  end

  def impersonated_session
    Session.where.not(impersonator_id: nil).sole
  end

  def audit_actions
    StaffAuditEvent.order(:id).pluck(:action)
  end

  # --- Authorization -------------------------------------------------------

  test "signed-out visitors get a 404 for starting and stopping" do
    assert_no_difference -> { Session.count } do
      post staff_user_impersonation_path(@user)
      assert_response :not_found
      post staff_user_impersonation_path(user_id: 0)
      assert_response :not_found
      delete impersonation_path
      assert_response :not_found
    end
  end

  test "signed-in non-staff get a 404 for starting and stopping" do
    sign_in_as users(:two)
    assert_no_difference -> { Session.count } do
      post staff_user_impersonation_path(@user)
      assert_response :not_found
      post staff_user_impersonation_path(user_id: 0)
      assert_response :not_found
      delete impersonation_path
      assert_response :not_found
    end
    assert_empty audit_actions
  end

  test "staff who aren't impersonating get a 404 for stopping" do
    sign_in_as @staff
    delete impersonation_path
    assert_response :not_found
  end

  test "a missing user is a 404 for staff" do
    sign_in_as @staff
    post staff_user_impersonation_path(user_id: 0)
    assert_response :not_found
  end

  test "starting requires sudo and comes back to the user's page" do
    sign_in_as @staff
    @staff.sessions.update_all(sudo_at: 1.hour.ago)

    assert_no_difference -> { Session.count } do
      post staff_user_impersonation_path(@user)
    end
    assert_redirected_to new_sudo_path(return_to: staff_user_path(@user))
    assert_empty audit_actions
  end

  test "starting is rate limited" do
    sign_in_as @staff
    10.times { post staff_user_impersonation_path(@staff) }
    post staff_user_impersonation_path(@user)
    assert_redirected_to staff_user_path(@user)
    assert_equal "Too many impersonation attempts. Try again later.", flash[:alert]
    assert_nil Session.find_by(user: @user, impersonator: @staff)
  end

  # --- Start -----------------------------------------------------------------

  test "staff start impersonating a user" do
    freeze_time do
      assert_difference -> { @user.sessions.count }, 1 do
        impersonate
      end
      assert_redirected_to root_path

      session = impersonated_session
      assert_equal @user, session.user
      assert_equal @staff, session.impersonator
      assert_equal 30.minutes.from_now, session.impersonation_expires_at
      assert_nil session.sudo_at
      assert_not session.sudo?
      # The staff session is kept, not destroyed.
      assert Session.exists?(@staff_session.id)
    end

    follow_redirect!
    assert_select "#impersonation-banner", text: /You are signed in as\s+one@example.com\s+\(staff: staff@example.com\)/
    assert_select "#impersonation-banner button", text: "Stop"
    # Now acting as the user: the staff link is gone.
    assert_select "a", text: "Staff", count: 0

    event = StaffAuditEvent.sole
    assert_equal "impersonation.start", event.action
    assert_equal @staff, event.staff_user
    assert_equal @user, event.target
    assert_equal "127.0.0.1", event.ip_address
  end

  test "the banner shows on every page, also inside the native apps" do
    impersonate
    get settings_sessions_path
    assert_select "#impersonation-banner", text: /one@example.com/
    get notifications_path, headers: { "User-Agent" => "Hotwire Native Android; Turbo Native Android" }
    assert_response :success
    # Web chrome is hidden in the app, the banner isn't.
    assert_select "header", count: 0
    assert_select "#impersonation-banner", text: /staff: staff@example.com/
  end

  test "there's no banner outside impersonation" do
    sign_in_as @staff
    get root_path
    assert_select "#impersonation-banner", count: 0
  end

  test "the staff user page offers to impersonate only users who can be" do
    sign_in_as @staff
    get staff_user_path(@user)
    assert_select "button", text: "Impersonate one@example.com"
    get staff_user_path(@staff)
    assert_select "button", text: /Impersonate/, count: 0
    assert_includes response.parsed_body.text, "You can't impersonate yourself."
  end

  # --- Refusals ----------------------------------------------------------------

  test "staff can't impersonate themselves" do
    sign_in_as @staff
    assert_no_difference -> { Session.count } do
      post staff_user_impersonation_path(@staff)
    end
    assert_redirected_to staff_user_path(@staff)
    assert_equal "You can't impersonate yourself.", flash[:alert]
    assert_empty audit_actions
  end

  test "staff can't impersonate other staff" do
    other = User.create!(email_address: "other-staff@example.com", password: valid_password)
    other.update!(staff: true)
    sign_in_as @staff
    assert_no_difference -> { Session.count } do
      post staff_user_impersonation_path(other)
    end
    assert_redirected_to staff_user_path(other)
    assert_equal "Staff can't be impersonated.", flash[:alert]
    assert_empty audit_actions
  end

  test "staff can't impersonate deleted users" do
    @user.soft_delete!
    sign_in_as @staff
    assert_no_difference -> { Session.count } do
      post staff_user_impersonation_path(@user)
    end
    assert_redirected_to staff_user_path(@user)
    assert_equal "Deleted users can't be impersonated.", flash[:alert]
    assert_empty audit_actions
  end

  test "an impersonated session can't start another impersonation" do
    impersonate
    assert_no_difference -> { Session.count } do
      post staff_user_impersonation_path(users(:two))
      assert_response :not_found
    end
    assert_equal [ "impersonation.start" ], audit_actions
  end

  # --- Stop ------------------------------------------------------------------

  test "stopping restores the staff session and writes one audit event" do
    impersonate
    impersonated = impersonated_session

    delete impersonation_path
    assert_redirected_to staff_user_path(@user)
    assert_not Session.exists?(impersonated.id)
    assert Session.exists?(@staff_session.id)
    assert_equal [ "impersonation.start", "impersonation.stop" ], audit_actions
    assert_equal @user, StaffAuditEvent.order(:id).last.target

    follow_redirect!
    assert_response :success
    assert_select "h1", "one@example.com"
    assert_select "#impersonation-banner", count: 0
    assert_select "a", text: "Staff"

    # The impersonated session can't be stopped twice.
    delete impersonation_path
    assert_response :not_found
    assert_equal 2, StaffAuditEvent.count
  end

  test "signing out while impersonating stops the impersonation" do
    impersonate
    delete session_path
    assert_redirected_to staff_user_path(@user)
    assert_equal [ "impersonation.start", "impersonation.stop" ], audit_actions
    assert_empty Session.where.not(impersonator_id: nil)
    follow_redirect!
    assert_response :success
  end

  test "stopping after the staff session was revoked signs the browser out" do
    impersonate
    Session.find(@staff_session.id).destroy

    delete impersonation_path
    assert_redirected_to new_session_path
    assert_equal [ "impersonation.start", "impersonation.stop" ], audit_actions
    get settings_sessions_path
    assert_redirected_to new_session_path
  end

  # --- Expiry ----------------------------------------------------------------

  test "an expired impersonation is ended on the next request" do
    impersonate
    impersonated = impersonated_session

    travel 29.minutes
    get settings_sessions_path
    assert_response :success
    assert_select "#impersonation-banner"

    travel 2.minutes
    get settings_sessions_path
    assert_redirected_to staff_user_path(@user)
    assert_match "has expired", flash[:alert]
    assert_not Session.exists?(impersonated.id)
    assert_equal [ "impersonation.start", "impersonation.expired" ], audit_actions

    follow_redirect!
    assert_response :success
    assert_select "#impersonation-banner", count: 0

    get root_path
    assert_equal 2, StaffAuditEvent.count
  end

  test "a request made after expiry is never performed as the user" do
    impersonate
    travel 31.minutes
    assert_no_difference -> { @user.api_tokens.count } do
      post settings_api_tokens_path, params: { api_token: { name: "Late" } }
    end
    assert_redirected_to staff_user_path(@user)
    assert_equal [ "impersonation.start", "impersonation.expired" ], audit_actions
  end

  # --- Sessions list ---------------------------------------------------------

  test "the impersonated session is hidden from the user's sessions list" do
    impersonate
    impersonated = impersonated_session

    get settings_sessions_path
    assert_select "##{dom_id(impersonated)}", count: 0

    # Nor does the user see it when they sign in themselves.
    reset!
    sign_in_as @user
    get settings_sessions_path
    assert_select "##{dom_id(impersonated)}", count: 0
    assert_select "##{dom_id(@user.sessions.not_impersonated.order(:id).last)}"
  end

  # --- Sensitive actions -----------------------------------------------------

  def assert_blocked
    assert_redirected_to root_path
    assert_equal "That isn't available while you're impersonating a user.", flash[:alert]
  end

  test "sudo can never be granted while impersonating" do
    impersonate
    get new_sudo_path
    assert_blocked
    post sudo_path, params: { password: valid_password }
    assert_blocked
    assert_nil impersonated_session.sudo_at
  end

  test "every sudo-protected action is blocked while impersonating" do
    enable_billing
    other_member = users(:two)
    accounts(:acme).account_users.create!(user: other_member, role: "member")
    token = api_tokens(:one_active)
    impersonate
    post account_switch_path(accounts(:acme))

    requests = [
      -> { get settings_new_account_deletion_path },
      -> { post settings_account_deletion_path, params: { confirmation: "DELETE" } },
      -> { get new_settings_two_factor_path },
      -> { post settings_two_factor_path, params: { code: "000000" } },
      -> { delete settings_two_factor_path, params: { code: "000000" } },
      -> { get new_settings_api_token_path },
      -> { post settings_api_tokens_path, params: { api_token: { name: "Sneaky" } } },
      -> { delete settings_api_token_path(token) },
      -> { delete settings_connected_account_path(connected_accounts(:one_github)) },
      -> { delete settings_session_path(@staff_session) },
      -> { delete others_settings_sessions_path },
      -> { delete account_path(accounts(:acme)) },
      -> { get new_account_ownership_transfer_path },
      -> { post account_ownership_transfer_path, params: { user_id: other_member.id } },
      -> { get new_account_checkout_path(accounts(:acme), plan: "pro_monthly") },
      -> { get new_account_support_pack_path(accounts(:acme)) },
      -> { post account_billing_portal_path(accounts(:acme)) }
    ]

    requests.each_with_index do |request, index|
      request.call
      assert_redirected_to root_path, "request ##{index} wasn't blocked"
      assert_equal "That isn't available while you're impersonating a user.", flash[:alert]
    end

    @user.reload
    assert_not @user.deleted?
    assert_not @user.two_factor_enabled?
    assert_nil token.reload.revoked_at
    assert ConnectedAccount.exists?(connected_accounts(:one_github).id)
    assert Session.exists?(@staff_session.id)
    assert Account.exists?(accounts(:acme).id)
    assert_equal @user, accounts(:acme).reload.owner
    assert_equal [ "impersonation.start" ], audit_actions
    assert_empty fake_checkout.started
    assert_empty fake_checkout.payments_started
    assert_empty fake_portal.opened
    assert_nil impersonated_session.sudo_at
  end

  test "confirming with a connected provider doesn't grant sudo while impersonating" do
    enable_oauth_providers(:github)
    mock_oauth(:github, uid: connected_accounts(:one_github).uid, email: @user.email_address)
    impersonate

    oauth_sign_in(:github)
    assert_blocked
    assert_nil impersonated_session.sudo_at
  end
end
