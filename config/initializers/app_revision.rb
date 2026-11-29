# Every response carries X-App-Revision: <commit SHA> when the host exposes
# the running commit (Railway: RAILWAY_GIT_COMMIT_SHA, Render:
# RENDER_GIT_COMMIT), so a deploy can confirm which release is answering
# (e.g. on GET /up). In development and test neither is set and no header
# is added.
module AppRevision
  HEADER = "X-App-Revision".freeze
  ENV_KEYS = %w[RAILWAY_GIT_COMMIT_SHA RENDER_GIT_COMMIT].freeze

  def self.sha(env = ENV)
    ENV_KEYS.each do |key|
      value = env[key].to_s.strip
      return value unless value.empty?
    end
    nil
  end

  # Adds the header to +headers+ in place when a SHA is known; returns +headers+.
  def self.apply!(headers, env = ENV)
    revision = sha(env)
    headers[HEADER] = revision if revision
    headers
  end
end

AppRevision.apply!(Rails.application.config.action_dispatch.default_headers)
