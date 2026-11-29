require "test_helper"

class ResendDeliveryTest < ActiveSupport::TestCase
  include ResendTestHelper

  setup do
    @user = users(:one)
    @key = fake_resend_api_key
    @log = StringIO.new
    @logger = ActiveSupport::Logger.new(@log)
  end

  test "posts the message to Resend with the key as a bearer token" do
    transport = RecordingTransport.new
    ResendDelivery.new(api_key: @key, transport: transport, logger: @logger).deliver!(PasswordsMailer.reset(@user).message)

    request = transport.requests.sole
    assert_equal "https://api.resend.com/emails", request.uri.to_s
    assert_equal "Bearer #{@key}", request.headers["Authorization"]
    assert_equal "application/json", request.headers["Content-Type"]

    json = request.json
    assert_equal [ @user.email_address ], json["to"]
    assert_equal ApplicationMailer.default_from, json["from"]
    assert_equal "Reset your password", json["subject"]
    assert_includes json["html"], "reset"
    assert_includes json["text"], "reset"
    assert_not_includes json["text"], "<html"
  end

  test "sends reply-to and attachments as base64" do
    mail = Mail.new do
      from "Team <team@example.com>"
      to "someone@example.com"
      reply_to "help@example.com"
      subject "Hello"
      body "Plain body"
    end
    mail.attachments["note.txt"] = "attached"

    transport = RecordingTransport.new
    ResendDelivery.new(api_key: @key, transport: transport, logger: @logger).deliver!(mail)

    json = transport.requests.sole.json
    assert_equal "Team <team@example.com>", json["from"]
    assert_equal [ "help@example.com" ], json["reply_to"]
    assert_equal "Plain body", json["text"]
    assert_nil json["html"]
    assert_equal [ { "filename" => "note.txt", "content" => Base64.strict_encode64("attached") } ], json["attachments"]
  end

  test "without a key nothing is posted and one line is logged" do
    transport = RecordingTransport.new
    previous = ENV.delete("RESEND_API_KEY")
    begin
      ResendDelivery.new(transport: transport, logger: @logger).deliver!(PasswordsMailer.reset(@user).message)
    ensure
      ENV["RESEND_API_KEY"] = previous if previous
    end

    assert_empty transport.requests
    assert_equal 1, @log.string.lines.size
    assert_includes @log.string, "skipped email"
    assert_not_includes @log.string, @user.email_address
  end

  test "reads the key from RESEND_API_KEY by default" do
    transport = RecordingTransport.new
    previous = ENV["RESEND_API_KEY"]
    ENV["RESEND_API_KEY"] = @key
    begin
      ResendDelivery.new(transport: transport, logger: @logger).deliver!(PasswordsMailer.reset(@user).message)
    ensure
      ENV["RESEND_API_KEY"] = previous
    end

    assert_equal "Bearer #{@key}", transport.requests.sole.headers["Authorization"]
  end

  test "an error answer raises without revealing the key" do
    transport = RecordingTransport.new(status: 401, body: %({"message":"API key #{@key} is invalid"}))

    error = assert_raises(ResendDelivery::Error) do
      ResendDelivery.new(api_key: @key, transport: transport, logger: @logger).deliver!(PasswordsMailer.reset(@user).message)
    end
    assert_includes error.message, "401"
    assert_not_includes error.message, @key
    assert_not_includes @log.string, @key
  end

  test "a network failure raises without revealing the key" do
    transport = RecordingTransport.new(error: SocketError.new("failed to reach api.resend.com with #{@key}"))

    error = assert_raises(ResendDelivery::Error) do
      ResendDelivery.new(api_key: @key, transport: transport, logger: @logger).deliver!(PasswordsMailer.reset(@user).message)
    end
    assert_includes error.message, "SocketError"
    assert_not_includes error.message, @key
  end

  test "the key is filtered from logged parameters" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter("RESEND_API_KEY" => @key, "api_key" => @key, "Authorization" => "Bearer #{@key}")

    assert_not_includes filtered.values.join, @key
  end

  test "is registered as the production delivery method" do
    assert_includes ActionMailer::Base.delivery_methods.keys, :resend
    assert_equal ResendDelivery, ActionMailer::Base.delivery_methods[:resend]
    assert_match(/config\.action_mailer\.delivery_method = :resend/, Rails.root.join("config/environments/production.rb").read)
  end

  test "the sender comes from MAIL_FROM with a default" do
    previous = ENV.delete("MAIL_FROM")
    begin
      assert_equal "JumpStart <onboarding@resend.dev>", PasswordsMailer.reset(@user).message[:from].to_s
      ENV["MAIL_FROM"] = "App <mail@example.com>"
      assert_equal "App <mail@example.com>", PasswordsMailer.reset(@user).message[:from].to_s
    ensure
      previous ? ENV["MAIL_FROM"] = previous : ENV.delete("MAIL_FROM")
    end
  end
end
