require "test_helper"

# Default headers are read once at boot, so the integration tests re-run the
# initializer's logic against the live default headers with the env var set,
# then restore both.
class AppRevisionTest < ActionDispatch::IntegrationTest
  SHA = "0123456789abcdef0123456789abcdef01234567".freeze

  setup do
    @saved_env = AppRevision::ENV_KEYS.index_with { |key| ENV[key] }
    @saved_headers = ActionDispatch::Response.default_headers.dup
    AppRevision::ENV_KEYS.each { |key| ENV.delete(key) }
  end

  teardown do
    @saved_env.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
    ActionDispatch::Response.default_headers.replace(@saved_headers)
  end

  test "GET /up carries X-App-Revision from RAILWAY_GIT_COMMIT_SHA" do
    ENV["RAILWAY_GIT_COMMIT_SHA"] = SHA
    AppRevision.apply!(ActionDispatch::Response.default_headers)

    get "/up"

    assert_response :success
    assert_equal SHA, response.headers["X-App-Revision"]
  end

  test "GET /up carries X-App-Revision from RENDER_GIT_COMMIT" do
    ENV["RENDER_GIT_COMMIT"] = SHA
    AppRevision.apply!(ActionDispatch::Response.default_headers)

    get "/up"

    assert_response :success
    assert_equal SHA, response.headers["X-App-Revision"]
  end

  test "GET /up has no X-App-Revision without a commit env var" do
    AppRevision.apply!(ActionDispatch::Response.default_headers)

    get "/up"

    assert_response :success
    assert_nil response.headers["X-App-Revision"]
  end

  test "sha prefers Railway, ignores blanks, and is nil when unset" do
    assert_nil AppRevision.sha({})
    assert_nil AppRevision.sha("RAILWAY_GIT_COMMIT_SHA" => "  ")
    assert_equal "abc", AppRevision.sha("RAILWAY_GIT_COMMIT_SHA" => "abc", "RENDER_GIT_COMMIT" => "def")
    assert_equal "def", AppRevision.sha("RAILWAY_GIT_COMMIT_SHA" => "", "RENDER_GIT_COMMIT" => "def")
  end

  test "apply! leaves headers untouched without a SHA" do
    headers = { "X-Frame-Options" => "SAMEORIGIN" }

    assert_equal({ "X-Frame-Options" => "SAMEORIGIN" }, AppRevision.apply!(headers, {}))
    assert_equal SHA, AppRevision.apply!(headers, "RAILWAY_GIT_COMMIT_SHA" => SHA)["X-App-Revision"]
  end

  test "test environment boots without the header" do
    assert_nil Rails.application.config.action_dispatch.default_headers["X-App-Revision"]
  end
end
