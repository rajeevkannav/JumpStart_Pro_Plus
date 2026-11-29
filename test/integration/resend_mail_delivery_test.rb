require "test_helper"

# The real flows deliver through ResendDelivery with a recording transport
# in place of the network.
class ResendMailDeliveryTest < ActionDispatch::IntegrationTest
  include ResendTestHelper

  setup do
    @user = users(:one)
    @key = fake_resend_api_key
    @log = StringIO.new
    @logger = ActiveSupport::Logger.new(@log)
  end

  test "a password reset is posted to Resend with recipient, sender, subject and both parts" do
    transport = RecordingTransport.new

    with_resend_delivery(api_key: @key, transport: transport, logger: @logger) do
      perform_enqueued_jobs do
        post passwords_path, params: { email_address: @user.email_address }
      end
    end

    assert_redirected_to new_session_path
    json = transport.requests.sole.json
    assert_equal [ @user.email_address ], json["to"]
    assert_equal ApplicationMailer.default_from, json["from"]
    assert_equal "Reset your password", json["subject"]
    assert_includes json["html"], "/passwords/"
    assert_includes json["text"], "/passwords/"
  end

  test "without a key nothing is posted and the reset still succeeds" do
    transport = RecordingTransport.new

    with_resend_delivery(api_key: "", transport: transport, logger: @logger) do
      perform_enqueued_jobs do
        post passwords_path, params: { email_address: @user.email_address }
      end
    end

    assert_redirected_to new_session_path
    assert_equal "Password reset instructions sent (if user with that email address exists).", flash[:notice]
    assert_empty transport.requests
    assert_includes @log.string, "skipped email"
  end

  test "a Resend error raises in the mail job, which is retried" do
    transport = RecordingTransport.new(status: 500, body: "boom")

    with_resend_delivery(api_key: @key, transport: transport, logger: @logger) do
      assert_raises(ResendDelivery::Error) { PasswordsMailer.reset(@user).deliver_now }

      job = MailDeliveryJob.new("PasswordsMailer", "reset", "deliver_now", args: [ @user ])
      assert_enqueued_with(job: MailDeliveryJob) { job.perform_now }
    end

    assert_equal 2, transport.requests.size
    assert_not_includes @log.string, @key
  end

  test "deliver_later uses the retrying mail job" do
    assert_enqueued_with(job: MailDeliveryJob) do
      post passwords_path, params: { email_address: @user.email_address }
    end
  end

  test "invitations still succeed when Resend fails" do
    sign_in_as @user
    post account_switch_path(accounts(:acme))
    transport = RecordingTransport.new(status: 500, body: "down")
    with_resend_delivery(api_key: @key, transport: transport, logger: @logger) do
      assert_difference -> { accounts(:acme).invitations.count } do
        post account_invitations_path, params: { account_invitation: { email_address: "invitee@example.com" } }
      end
    end

    assert_redirected_to account_invitations_path
    assert_equal [ "invitee@example.com" ], transport.requests.sole.json["to"]
  end
end
