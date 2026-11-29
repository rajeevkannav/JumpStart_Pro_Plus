require "net/http"
require "json"
require "base64"

# Action Mailer delivery method that sends mail over HTTPS through Resend's
# API (https://resend.com/docs/api-reference/emails/send-email). Free hosts
# block outbound SMTP, so production mail goes through this instead.
#
# Registered as :resend in config/initializers/resend.rb.
#
# Settings:
#   api_key:   Resend API key. Defaults to ENV["RESEND_API_KEY"]. When blank,
#              nothing is sent: one line per skipped email is logged.
#   transport: anything responding to call(uri, headers, body) and returning
#              an object with #code and #body (a Net::HTTPResponse works).
#              Defaults to an HTTPS POST with Net::HTTP; tests inject a
#              recording transport so they never reach the network.
#   logger:    defaults to Rails.logger.
#
# A non-2xx answer or a network failure raises ResendDelivery::Error so the
# mail job retries. The API key never appears in logs or error messages.
class ResendDelivery
  ENDPOINT = URI("https://api.resend.com/emails").freeze
  FILTERED = "[FILTERED]".freeze

  class Error < StandardError; end

  # POSTs JSON with Net::HTTP over TLS.
  class NetHttpTransport
    def call(uri, headers, body)
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15, write_timeout: 15) do |http|
        request = Net::HTTP::Post.new(uri)
        headers.each { |name, value| request[name] = value }
        request.body = body
        http.request(request)
      end
    end
  end

  attr_accessor :settings

  def initialize(settings = {})
    @settings = settings.to_h.symbolize_keys
  end

  def deliver!(mail)
    if api_key.blank?
      logger&.info("[mail] RESEND_API_KEY is not set; skipped email #{mail.subject.to_s.inspect} (#{Array(mail.to).size} recipient(s))")
      return
    end

    response = transport.call(ENDPOINT, headers, JSON.generate(payload(mail)))
    code = response.code.to_i
    return response if code.between?(200, 299)

    raise Error, scrub("Resend rejected the email (HTTP #{code}): #{response.body.to_s.truncate(500)}")
  rescue Error
    raise
  rescue StandardError => e
    raise Error, scrub("Resend request failed: #{e.class}: #{e.message}")
  end

  def payload(mail)
    {
      from: Array(mail[:from]&.formatted).first || Array(mail.from).first,
      to: Array(mail.to),
      cc: Array(mail.cc).presence,
      bcc: Array(mail.bcc).presence,
      reply_to: Array(mail.reply_to).presence,
      subject: mail.subject.to_s,
      html: part_body(mail, "text/html"),
      text: part_body(mail, "text/plain"),
      attachments: attachments(mail).presence
    }.compact
  end

  private
    def api_key
      settings.key?(:api_key) && !settings[:api_key].nil? ? settings[:api_key] : ENV["RESEND_API_KEY"]
    end

    def transport
      settings[:transport] || NetHttpTransport.new
    end

    def logger
      settings.key?(:logger) ? settings[:logger] : Rails.logger
    end

    def headers
      {
        "Authorization" => "Bearer #{api_key}",
        "Content-Type" => "application/json",
        "User-Agent" => "jumpstart-pro-plus-mailer"
      }
    end

    # The decoded body of the first part with this MIME type (or of the
    # message itself when it isn't multipart).
    def part_body(mail, mime_type)
      part =
        if mail.multipart?
          mime_type == "text/html" ? mail.html_part : mail.text_part
        elsif mail.mime_type.to_s.start_with?(mime_type) || (mime_type == "text/plain" && mail.mime_type.nil?)
          mail
        end
      part&.decoded.presence
    end

    def attachments(mail)
      mail.attachments.reject(&:inline?).map do |attachment|
        { filename: attachment.filename, content: Base64.strict_encode64(attachment.decoded) }
      end
    end

    def scrub(message)
      key = api_key.to_s
      key.empty? ? message : message.gsub(key, FILTERED)
    end
end
