# A personal API token for /api/v1. The plain token ("jsp_" + 32 random
# URL-safe bytes) is returned once by ApiToken.generate and never stored:
# only its SHA-256 digest is, so a database leak exposes no usable tokens.
# Revoking keeps the row (with revoked_at) so the list shows what existed.
class ApiToken < ApplicationRecord
  PREFIX = "jsp_".freeze
  BYTES = 32
  # Choices offered when creating a token (nil = never expires).
  EXPIRY_OPTIONS = {
    "30" => 30.days,
    "90" => 90.days,
    "365" => 365.days,
    "never" => nil
  }.freeze
  DEFAULT_EXPIRY = "90".freeze
  # Keeps the table small on the free tier.
  MAX_ACTIVE_PER_USER = 25
  # last_used_at is written at most this often per token.
  USAGE_RESOLUTION = 1.minute

  belongs_to :user

  validates :name, presence: true, length: { maximum: 100 }
  validates :token_digest, presence: true, uniqueness: true
  validate :within_active_limit, on: :create

  scope :not_revoked, -> { where(revoked_at: nil) }
  scope :unexpired, -> { where(expires_at: nil).or(where(expires_at: Time.current..)) }
  scope :active, -> { not_revoked.unexpired }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  # Builds and saves a token for +user+. Returns [token, plain]; the plain
  # value can't be recovered afterwards. On validation errors the token is
  # unsaved and plain is nil.
  def self.generate(user:, name:, expires_in: nil)
    plain = PREFIX + SecureRandom.urlsafe_base64(BYTES)
    token = user.api_tokens.new(name: name, token_digest: digest(plain),
      expires_at: expires_in && Time.current + expires_in)
    token.save ? [ token, plain ] : [ token, nil ]
  end

  def self.digest(plain)
    OpenSSL::Digest::SHA256.hexdigest(plain.to_s)
  end

  # The active token matching +plain+ whose user isn't soft deleted, or nil.
  def self.authenticate(plain)
    plain = plain.to_s
    return unless plain.start_with?(PREFIX) && plain.length.between?(PREFIX.length + 1, 200)

    candidate = digest(plain)
    token = active.joins(:user).merge(User.active).find_by(token_digest: candidate)
    token if token && ActiveSupport::SecurityUtils.secure_compare(token.token_digest, candidate)
  end

  def revoked?
    revoked_at.present?
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  def active?
    !revoked? && !expired?
  end

  def status
    if revoked? then "Revoked"
    elsif expired? then "Expired"
    else "Active"
    end
  end

  # Idempotent; the conditional UPDATE keeps the first revocation time.
  def revoke!
    self.class.where(id: id, revoked_at: nil).update_all(revoked_at: Time.current, updated_at: Time.current)
    reload
  end

  # Records a successful API request without writing on every call.
  def record_use!
    return if last_used_at && last_used_at > USAGE_RESOLUTION.ago

    update_column(:last_used_at, Time.current)
  end

  private
    def within_active_limit
      return unless user && user.api_tokens.active.count >= MAX_ACTIVE_PER_USER

      errors.add(:base, "You can have at most #{MAX_ACTIVE_PER_USER} active tokens. Revoke one first.")
    end
end
