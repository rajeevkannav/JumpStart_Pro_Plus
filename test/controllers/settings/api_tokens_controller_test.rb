require "test_helper"

class Settings::ApiTokensControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @mine = api_tokens(:one_active)
    @theirs = api_tokens(:two_active)
  end

  test "every action requires sign-in" do
    get settings_api_tokens_path
    assert_redirected_to new_session_path

    get new_settings_api_token_path
    assert_redirected_to new_session_path

    assert_no_difference -> { ApiToken.count } do
      post settings_api_tokens_path, params: { api_token: { name: "CI" } }
    end
    assert_redirected_to new_session_path

    delete settings_api_token_path(@mine)
    assert_redirected_to new_session_path
    assert_not @mine.reload.revoked?
  end

  test "index lists only my tokens with their status" do
    sign_in_as @user
    revoked, _plain = ApiToken.generate(user: @user, name: "Old script")
    revoked.revoke!

    get settings_api_tokens_path

    assert_response :success
    assert_select "h1", "API tokens"
    assert_match @mine.name, response.body
    assert_match "Old script", response.body
    assert_match "Revoked", response.body
    assert_match "Never used", response.body
    assert_no_match @theirs.name, response.body
    assert_select "button", text: "Revoke", count: 1
  end

  test "settings links to API tokens" do
    sign_in_as @user
    get settings_sessions_path
    assert_select "a[href=?]", settings_api_tokens_path, text: "API tokens"
  end

  test "creating shows the plain token once and stores only its digest" do
    sign_in_as @user

    assert_difference -> { @user.api_tokens.count } => 1 do
      post settings_api_tokens_path, params: { api_token: { name: "Reporting" }, expires_in: "30" }
    end

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    plain = css_select("#plain_token").first["value"]
    assert plain.start_with?("jsp_")

    token = @user.api_tokens.newest_first.first
    assert_equal "Reporting", token.name
    assert_equal ApiToken.digest(plain), token.token_digest
    assert_in_delta 30.days.from_now, token.expires_at, 1.minute
    assert_equal token, ApiToken.authenticate(plain)

    get settings_api_tokens_path
    assert_match "Reporting", response.body
    assert_no_match plain, response.body
  end

  test "creating with an unknown expiry falls back to the default" do
    sign_in_as @user
    post settings_api_tokens_path, params: { api_token: { name: "CI" }, expires_in: "9999" }
    assert_in_delta 90.days.from_now, @user.api_tokens.newest_first.first.expires_at, 1.minute
  end

  test "creating a token that never expires" do
    sign_in_as @user
    post settings_api_tokens_path, params: { api_token: { name: "CI" }, expires_in: "never" }
    assert_nil @user.api_tokens.newest_first.first.expires_at
  end

  test "creating ignores a user_id in params" do
    sign_in_as @user
    assert_no_difference -> { users(:two).api_tokens.count } do
      post settings_api_tokens_path, params: { api_token: { name: "Sneaky", user_id: users(:two).id } }
    end
    assert_equal "Sneaky", @user.api_tokens.newest_first.first.name
  end

  test "creating without a name shows errors" do
    sign_in_as @user

    assert_no_difference -> { ApiToken.count } do
      post settings_api_tokens_path, params: { api_token: { name: "" } }
    end
    assert_response :unprocessable_entity
    assert_match "Name can&#39;t be blank", response.body
  end

  test "new and create require sudo" do
    sign_in_as @user
    travel 16.minutes

    get new_settings_api_token_path
    assert_redirected_to new_sudo_path(return_to: new_settings_api_token_path)

    assert_no_difference -> { ApiToken.count } do
      post settings_api_tokens_path, params: { api_token: { name: "CI" } }
    end
    assert_redirected_to new_sudo_path(return_to: new_settings_api_token_path)

    post sudo_path, params: { password: valid_password, return_to: new_settings_api_token_path }
    assert_redirected_to new_settings_api_token_path
    follow_redirect!
    assert_response :success

    assert_difference -> { ApiToken.count } => 1 do
      post settings_api_tokens_path, params: { api_token: { name: "CI" } }
    end
  end

  test "revoking requires sudo" do
    sign_in_as @user
    travel 16.minutes

    delete settings_api_token_path(@mine)
    assert_redirected_to new_sudo_path(return_to: settings_api_tokens_path)
    assert_not @mine.reload.revoked?
  end

  test "revoking marks my token revoked without deleting it" do
    sign_in_as @user
    token, plain = ApiToken.generate(user: @user, name: "CI")

    assert_no_difference -> { ApiToken.count } do
      delete settings_api_token_path(token)
    end

    assert_redirected_to settings_api_tokens_path
    assert token.reload.revoked?
    assert_nil ApiToken.authenticate(plain)
    follow_redirect!
    assert_match "is revoked", response.body
  end

  test "another user's token is a 404 and stays active" do
    sign_in_as @user

    delete settings_api_token_path(@theirs)

    assert_response :not_found
    assert_not @theirs.reload.revoked?
  end

  test "an unknown token id is a 404" do
    sign_in_as @user
    delete settings_api_token_path(id: ApiToken.maximum(:id).to_i + 1000)
    assert_response :not_found
  end

  test "users of the same team account still can't see or revoke each other's tokens" do
    team = Account.create!(name: "Team", personal: false, owner: @user)
    team.account_users.create!(user: @user, role: "owner")
    team.account_users.create!(user: users(:two), role: "admin")

    sign_in_as users(:two)
    get settings_api_tokens_path
    assert_no_match @mine.name, response.body

    delete settings_api_token_path(@mine)
    assert_response :not_found
    assert_not @mine.reload.revoked?
  end
end
