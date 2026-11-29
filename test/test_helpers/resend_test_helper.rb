require "resend_delivery"

# A fake Resend: records each request instead of calling the network, and
# answers with the given HTTP status (or raises the given error).
module ResendTestHelper
  class RecordingTransport
    Response = Struct.new(:code, :body)
    Request = Struct.new(:uri, :headers, :body) do
      def json = JSON.parse(body)
    end

    attr_reader :requests

    def initialize(status: 200, body: %({"id":"email_test"}), error: nil)
      @status, @body, @error = status, body, error
      @requests = []
    end

    def call(uri, headers, body)
      @requests << Request.new(uri, headers, body)
      raise @error if @error

      Response.new(@status.to_s, @body)
    end
  end

  def fake_resend_api_key = "re_#{SecureRandom.alphanumeric(24)}"

  # Sends mail through ResendDelivery for the duration of the block.
  def with_resend_delivery(**settings)
    previous_method = ActionMailer::Base.delivery_method
    previous_settings = ActionMailer::Base.resend_settings
    ActionMailer::Base.delivery_method = :resend
    ActionMailer::Base.resend_settings = settings
    yield
  ensure
    ActionMailer::Base.delivery_method = previous_method
    ActionMailer::Base.resend_settings = previous_settings
  end
end
