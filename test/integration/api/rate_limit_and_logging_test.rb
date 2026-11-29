require "test_helper"

class Api::RateLimitAndLoggingTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
  end

  test "the 61st request in a minute gets a JSON 429" do
    plain = api_token_for(@user)

    freeze_time do
      60.times do
        get api_v1_me_url, headers: bearer(plain)
        assert_response :ok
      end

      get api_v1_accounts_url, headers: bearer(plain)

      assert_response :too_many_requests
      assert_equal({ "error" => "rate_limited" }, json_body)
    end
  end

  test "the limit is per token and resets after a minute" do
    plain = api_token_for(@user)
    other = api_token_for(@user)

    freeze_time do
      61.times { get api_v1_me_url, headers: bearer(plain) }
      assert_response :too_many_requests

      get api_v1_me_url, headers: bearer(other)
      assert_response :ok

      travel 61.seconds
      get api_v1_me_url, headers: bearer(plain)
      assert_response :ok
    end
  end

  test "unauthenticated requests don't use up a token's allowance" do
    plain = api_token_for(@user)

    freeze_time do
      70.times { get api_v1_me_url }
      assert_response :unauthorized

      get api_v1_me_url, headers: bearer(plain)
      assert_response :ok
    end
  end

  test "tokens never appear in the logs" do
    plain = api_token_for(@user)
    output = capture_log do
      get api_v1_me_url, headers: bearer(plain)
      assert_response :ok
      # Even a token mistakenly sent as a parameter is filtered.
      get api_v1_accounts_url, params: { token: plain }, headers: bearer(plain)
      assert_response :ok
      get api_v1_me_url, headers: bearer(plain + "x")
      assert_response :unauthorized
    end

    assert_includes output, "/api/v1/me"
    assert_not_includes output, plain
    assert_not_includes output, plain.delete_prefix(ApiToken::PREFIX)
  end

  test "token and Authorization parameters are filtered" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    plain = api_token_for(@user)

    filtered = filter.filter("token" => plain, "api_token" => plain, "Authorization" => "Bearer #{plain}", "HTTP_AUTHORIZATION" => "Bearer #{plain}")

    assert filtered.values.none? { |value| value.to_s.include?(plain) }
  end

  private
    def capture_log
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io)
      logger.level = :debug
      previous_level = Rails.logger.level
      Rails.logger.level = :debug
      Rails.logger.broadcast_to(logger)
      yield
      io.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
      Rails.logger.level = previous_level
    end
end
