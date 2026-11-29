require "test_helper"

# Authorization and cross-tenant isolation for every /api/v1 action: the
# token's user sees only themselves and their own accounts; everything else
# is a 404 that looks the same as a record that doesn't exist.
class Api::V1EndpointsTest < ActionDispatch::IntegrationTest
  setup do
    @one = users(:one)
    @two = users(:two)
    @one_token = api_token_for(@one)
    @two_token = api_token_for(@two)
  end

  # GET /api/v1/me

  test "me returns the token's own user" do
    get api_v1_me_url, headers: bearer(@one_token)

    assert_response :ok
    assert_equal({
      "id" => @one.id,
      "name" => "one",
      "email" => @one.email_address,
      "two_factor_enabled" => false,
      "created_at" => @one.created_at.iso8601
    }, json_body)
  end

  test "me reports two-factor status" do
    enable_two_factor_for(@one)

    get api_v1_me_url, headers: bearer(@one_token)

    assert_response :ok
    assert_equal true, json_body["two_factor_enabled"]
  end

  test "me with another user's token returns that user, never the first" do
    get api_v1_me_url, headers: bearer(@two_token)

    assert_response :ok
    assert_equal @two.id, json_body["id"]
    assert_equal @two.email_address, json_body["email"]
  end

  test "me exposes no secrets" do
    enable_two_factor_for(@one)

    get api_v1_me_url, headers: bearer(@one_token)

    body = response.body
    assert_not_includes body, "password"
    assert_not_includes body, "otp"
    assert_not_includes body, @one.reload.otp_secret
  end

  # GET /api/v1/accounts

  test "accounts lists only the user's accounts with their role and plan" do
    get api_v1_accounts_url, headers: bearer(@one_token)

    assert_response :ok
    accounts = json_body.fetch("accounts")
    assert_equal [ accounts(:one_personal).id, accounts(:acme).id ], accounts.map { |a| a["id"] }

    personal = accounts.first
    assert_equal accounts(:one_personal).name, personal["name"]
    assert_equal true, personal["personal"]
    assert_equal "owner", personal["role"]
    assert_equal({ "id" => "free", "name" => Plan.free.name }, personal["plan"])

    assert_equal false, accounts.second["personal"]
  end

  test "accounts never includes another tenant's accounts" do
    get api_v1_accounts_url, headers: bearer(@two_token)

    assert_response :ok
    ids = json_body.fetch("accounts").map { |a| a["id"] }
    assert_equal [ accounts(:two_personal).id, accounts(:globex).id ], ids
    assert_not_includes ids, accounts(:acme).id
    assert_not_includes ids, accounts(:one_personal).id
  end

  test "accounts shows a member's role in a team account" do
    AccountUser.create!(account: accounts(:globex), user: @one, role: "member")

    get api_v1_accounts_url, headers: bearer(@one_token)

    globex = json_body.fetch("accounts").find { |a| a["id"] == accounts(:globex).id }
    assert_equal "member", globex["role"]
  end

  # GET /api/v1/accounts/:id

  test "show returns an account the user belongs to" do
    get api_v1_account_url(accounts(:acme)), headers: bearer(@one_token)

    assert_response :ok
    assert_equal({
      "id" => accounts(:acme).id,
      "name" => "Acme",
      "personal" => false,
      "role" => "owner",
      "plan" => { "id" => "free", "name" => Plan.free.name }
    }, json_body)
  end

  test "show returns an admin's role" do
    AccountUser.create!(account: accounts(:globex), user: @one, role: "admin")

    get api_v1_account_url(accounts(:globex)), headers: bearer(@one_token)

    assert_response :ok
    assert_equal "admin", json_body["role"]
  end

  test "show of an account the user isn't in is a 404" do
    [ accounts(:globex), accounts(:two_personal) ].each do |account|
      get api_v1_account_url(account), headers: bearer(@one_token)

      assert_not_found
    end
  end

  test "show of another user's accounts is a 404 for them too" do
    [ accounts(:acme), accounts(:one_personal) ].each do |account|
      get api_v1_account_url(account), headers: bearer(@two_token)

      assert_not_found
    end
  end

  test "a missing account looks the same as someone else's" do
    get api_v1_account_url(id: Account.maximum(:id) + 1000), headers: bearer(@one_token)
    missing = [ response.status, response.body ]

    get api_v1_account_url(accounts(:globex)), headers: bearer(@one_token)

    assert_equal missing, [ response.status, response.body ]
    assert_not_found
  end

  test "a non-numeric account id is a 404" do
    get "/api/v1/accounts/not-a-number", headers: bearer(@one_token)

    assert_not_found
  end

  test "after leaving an account it is a 404" do
    membership = AccountUser.create!(account: accounts(:globex), user: @one, role: "member")
    accounts(:globex).remove_member!(membership)

    get api_v1_account_url(accounts(:globex)), headers: bearer(@one_token)

    assert_not_found
  end

  test "every action needs a token" do
    [ api_v1_me_url, api_v1_accounts_url, api_v1_account_url(accounts(:acme)) ].each do |url|
      get url

      assert_response :unauthorized, url
      assert_equal({ "error" => "unauthorized" }, json_body)
    end
  end

  # Anything else

  test "unknown API paths and verbs are a JSON 404" do
    [
      [ :get, "/api/v1/users" ],
      [ :get, "/api/v1/accounts/#{accounts(:acme).id}/members" ],
      [ :delete, "/api/v1/accounts/#{accounts(:acme).id}" ],
      [ :patch, "/api/v1/accounts/#{accounts(:acme).id}" ],
      [ :post, "/api/v1/accounts" ],
      [ :put, "/api/v1/me" ]
    ].each do |verb, path|
      send(verb, path, headers: bearer(@one_token))

      assert_not_found "#{verb} #{path}"
    end
    assert Account.exists?(accounts(:acme).id)
  end

  test "unknown API paths need a token too" do
    get "/api/v1/users"

    assert_response :unauthorized
  end

  private
    def assert_not_found(message = nil)
      assert_response :not_found, message
      assert_equal({ "error" => "not_found" }, json_body, message)
    end
end
