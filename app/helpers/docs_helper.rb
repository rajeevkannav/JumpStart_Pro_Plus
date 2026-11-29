# Example requests and responses for the API reference (/docs/api). They are
# code samples, not prose, so they stay here rather than in the locale files;
# the explanations around them are translated (docs.api.*).
module DocsHelper
  # A placeholder, never a working token (see ApiDocsTest).
  API_TOKEN_PLACEHOLDER = "jsp_YOUR_TOKEN".freeze

  API_EXAMPLE_USER = {
    id: 1, name: "Ada Lovelace", email: "ada@example.com", two_factor_enabled: false, created_at: "2026-01-15T09:30:00Z"
  }.freeze
  API_EXAMPLE_PERSONAL_ACCOUNT = { id: 1, name: "Ada Lovelace", personal: true, role: "owner", plan: { id: 1, name: "Free" } }.freeze
  API_EXAMPLE_TEAM_ACCOUNT = { id: 7, name: "Analytical Engines", personal: false, role: "member", plan: { id: 2, name: "Pro" } }.freeze
  API_EXAMPLE_SIGN_IN = '{"email_address": "ada@example.com", "password": "YOUR_PASSWORD", "device_name": "Ada\'s iPhone"}'.freeze

  # A curl command for +path+ on this host. With +json+ it posts that body;
  # otherwise it sends the placeholder bearer token.
  def api_example_curl(path, method: nil, json: nil)
    lines = [ [ "curl", ("-X #{method}" if method), "#{request.base_url}#{path}" ].compact.join(" ") ]
    if json
      lines << %(-H "Content-Type: application/json")
      lines << "-d '#{json}'"
    else
      lines << %(-H "Authorization: Bearer #{API_TOKEN_PLACEHOLDER}")
    end
    lines.join(" \\\n  ")
  end

  # "201 Created": an HTTP status code with its standard reason phrase.
  def api_status(code)
    "#{code} #{Rack::Utils::HTTP_STATUS_CODES.fetch(code)}"
  end

  def api_example_json(value)
    JSON.pretty_generate(value)
  end
end
