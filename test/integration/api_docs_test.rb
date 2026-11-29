require "test_helper"

class ApiDocsTest < ActionDispatch::IntegrationTest
  # Every route under /api/v1 as [verb, path], e.g. ["GET", "/api/v1/accounts/:id"].
  def api_v1_routes
    Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.delete_suffix("(.:format)")
      [ route.verb.to_s, path ] if path.start_with?("/api/v1/")
    end.uniq
  end

  test "is public" do
    get api_docs_path
    assert_response :success
    assert_select "h1", "API reference"
  end

  test "works when signed in" do
    sign_in_as users(:one)
    get api_docs_path
    assert_response :success
    assert_select "h1", "API reference"
  end

  test "mentions every /api/v1 route with its method" do
    routes = api_v1_routes
    assert_operator routes.size, :>=, 5, "expected the API routes to be found"

    get api_docs_path
    page = response.parsed_body.text.squish

    routes.each do |verb, path|
      assert_includes page, path, "#{path} is missing from /docs/api"
      if verb.match?(/\A[A-Z]+\z/)
        assert_includes page, "#{verb} #{path}", "#{verb} #{path} is missing from /docs/api"
      end
    end
  end

  test "documents authentication, errors, rate limits and Hotwire Native URLs" do
    get api_docs_path
    page = response.parsed_body.text.squish

    assert_includes page, "Authorization: Bearer jsp_"
    assert_includes page, "otp_code"
    assert_includes page, "curl"
    %w[ 401 404 429 ].each { |status| assert_includes page, status }
    assert_includes page, "rate_limited"
    assert_includes page, "#{Api::V1::BaseController::RATE_LIMIT} requests a minute per token"
    assert_includes page, "/configurations/ios_v1.json"
    assert_includes page, "/configurations/android_v1.json"
    assert_select "a[href=?]", settings_api_tokens_path
  end

  test "examples use placeholders, never real tokens" do
    user = users(:one)
    plain = api_token_for(user)
    sign_in_as user

    get api_docs_path
    assert_response :success
    assert_not_includes response.body, plain
    response.body.scan(/jsp_[A-Za-z0-9_-]+/).uniq.each do |token|
      assert_nil ApiToken.authenticate(token), "#{token} on the page is a working token"
      assert_operator token.length, :<, ApiToken::PREFIX.length + 20, "#{token} looks like a real token"
    end
  end

  test "documented Hotwire Native URLs are served" do
    get api_docs_path
    response.parsed_body.text.scan(%r{/configurations/\w+\.json}).uniq.each do |path|
      get path
      assert_response :success, "#{path} should be served"
    end
  end

  test "linked from the footer" do
    get root_path
    assert_select "footer a[href=?]", api_docs_path, text: "API docs"
  end

  test "linked from the API tokens settings page" do
    sign_in_as users(:one)
    get settings_api_tokens_path
    assert_response :success
    assert_select "main a[href=?]", api_docs_path
  end

  test "Hotwire Native apps get the page without web chrome" do
    get api_docs_path, headers: { "User-Agent" => "Hotwire Native iOS; Turbo Native iOS" }
    assert_response :success
    assert_select "h1", "API reference"
    assert_select "footer", count: 0
  end
end
