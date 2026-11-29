require "test_helper"

# /staff/users is a read-only directory for global staff. Everyone else gets
# a 404, and the pages never render secrets.
class Staff::UsersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @staff = User.create!(email_address: "staff@example.com", password: valid_password)
    @staff.update!(staff: true)
    @user = users(:one)
  end

  def assert_every_action_not_found
    get staff_users_path
    assert_response :not_found
    get staff_users_path(q: "one")
    assert_response :not_found
    get staff_user_path(@user)
    assert_response :not_found
    # A missing id looks exactly like an existing one.
    get staff_user_path(id: 0)
    assert_response :not_found
  end

  test "signed-out visitors get a 404 on every action" do
    assert_every_action_not_found
  end

  test "signed-in non-staff get a 404 on every action" do
    sign_in_as users(:two)
    assert_every_action_not_found
  end

  test "account owners who aren't staff get a 404 on every action" do
    sign_in_as @user
    post account_switch_path(accounts(:acme))
    assert_every_action_not_found
  end

  test "a staff user who was soft-deleted gets a 404" do
    sign_in_as @staff
    @staff.update_column(:deleted_at, Time.current)
    assert_every_action_not_found
  end

  test "staff list users newest first" do
    @user.update_column(:created_at, 2.days.ago)
    users(:two).update_column(:created_at, 1.day.ago)
    sign_in_as @staff

    get staff_users_path
    assert_response :success
    assert_select "h1", "Users"
    emails = css_select("li[id^=staff_user_] a").map(&:text)
    assert_equal [ "staff@example.com", "two@example.com", "one@example.com" ], emails.first(3)
  end

  test "staff search by case-insensitive email prefix" do
    sign_in_as @staff
    get staff_users_path(q: "  TWO@ ")
    assert_response :success
    assert_select "a", text: "two@example.com"
    assert_select "a", text: "one@example.com", count: 0
  end

  test "search treats wildcards literally" do
    sign_in_as @staff
    get staff_users_path(q: "%")
    assert_response :success
    assert_select "a", text: "one@example.com", count: 0
    assert_match "No users with an email starting with", response.body
  end

  test "users are paginated 25 per page" do
    30.times { |i| User.create!(email_address: "bulk#{i}@example.com", password: valid_password) }
    sign_in_as @staff

    get staff_users_path(q: "bulk")
    assert_equal 25, css_select("li[id^=staff_user_]").size
    assert_select "a[rel=next][href=?]", staff_users_path(q: "bulk", page: 2)

    get staff_users_path(q: "bulk", page: 2)
    assert_equal 5, css_select("li[id^=staff_user_]").size
    assert_select "a[rel=prev]"
    assert_select "a[rel=next]", count: 0
  end

  test "staff see a user's accounts, roles, dates and counts" do
    @user.update!(otp_secret: User.generate_otp_secret, otp_enabled_at: Time.current)
    plain_codes = RecoveryCode.regenerate_for(@user)
    plain_token = api_token_for(@user)
    @user.sessions.create!(user_agent: "Test", ip_address: "127.0.0.1")
    session_ids = @user.sessions.pluck(:id)

    sign_in_as @staff
    get staff_user_path(@user)
    assert_response :success

    assert_select "h1", "one@example.com"
    assert_select "dt", "Two-factor authentication"
    assert_select "dd", "On"
    assert_select "div", text: /Active sessions\s*#{session_ids.size}/
    assert_select "div", text: /Active API tokens\s*#{@user.api_tokens.active.count}/
    assert_select "div", text: /Staff\s*No/
    assert_select "div", text: /Deleted\s*No/
    assert_select "##{dom_id(@user.personal_account, :staff)}", text: /Personal.*Owner/m
    @user.account_users.where.not(account: @user.personal_account).find_each do |membership|
      assert_select "##{dom_id(membership.account, :staff)}", text: /Team.*#{membership.role.capitalize}/m
    end

    body = response.body
    assert_not_includes body, @user.password_digest
    assert_not_includes body, @user.otp_secret
    assert_not_includes body, plain_token
    @user.api_tokens.pluck(:token_digest).each { |digest| assert_not_includes body, digest }
    @user.recovery_codes.pluck(:code_digest).each { |digest| assert_not_includes body, digest }
    plain_codes.each { |code| assert_not_includes body, code }
    assert_not_includes body, "session_id"
  end

  test "staff see when a user was deleted" do
    @user.soft_delete!
    sign_in_as @staff
    get staff_user_path(@user)
    assert_response :success
    assert_select "div", text: /Deleted\s*#{Regexp.escape(I18n.l(@user.deleted_at, format: :long))}/
  end
end
