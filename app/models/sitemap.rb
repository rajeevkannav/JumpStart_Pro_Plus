# The public, indexable pages of the app: what GET /sitemap.xml lists and
# what search engines may index. Nothing that needs a session belongs here.
module Sitemap
  ROUTES = %i[ root new_session new_registration new_password api_docs ].freeze

  # Absolute URLs of the public pages, under base_url (see .base_url).
  def self.urls(base_url)
    helpers = Rails.application.routes.url_helpers
    ROUTES.map { |name| base_url + helpers.public_send(:"#{name}_path") }
  end

  # Scheme and host for canonical and sitemap URLs: https://APP_HOST in
  # production (so a proxy's Host header can't change them), otherwise the
  # request's own base URL.
  def self.base_url(request, production: Rails.env.production?)
    host = ENV["APP_HOST"].presence if production
    host ? "https://#{host}" : request.base_url
  end
end
