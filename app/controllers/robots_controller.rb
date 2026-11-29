# GET /robots.txt — crawl rules. Public pages (home, sign in, sign up,
# password reset, API docs) may be crawled; everything behind sign-in or
# staff-only is disallowed. The robots standard needs an absolute Sitemap
# URL, so it is built from Sitemap.base_url (https://APP_HOST in production,
# the request's base URL elsewhere). Holds no user data; skips sessions.
class RobotsController < ActionController::API
  DISALLOWED = %w[ /staff /settings /account /accounts /api /notifications ].freeze

  def show
    expires_in 1.hour, public: true
    render plain: body_for(Sitemap.base_url(request)), content_type: "text/plain"
  end

  private
    def body_for(base_url)
      lines = [ "# See https://www.robotstxt.org/robotstxt.html", "User-agent: *", "Allow: /" ]
      lines += DISALLOWED.map { |path| "Disallow: #{path}" }
      lines << ""
      lines << "Sitemap: #{base_url}#{Rails.application.routes.url_helpers.sitemap_path}"
      lines.join("\n") + "\n"
    end
end
