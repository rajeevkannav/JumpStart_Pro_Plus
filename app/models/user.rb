class User < ApplicationRecord
  # Validations are ours (below): people who signed up with GitHub or
  # Google have no password until they set one.
  has_secure_password validations: false
  has_many :sessions, dependent: :destroy
  has_many :connected_accounts, dependent: :delete_all
  has_many :account_users, dependent: :destroy
  has_many :accounts, through: :account_users
  has_many :owned_accounts, class_name: "Account", foreign_key: :owner_id, inverse_of: :owner
  has_one :personal_account, -> { where(personal: true) }, class_name: "Account", foreign_key: :owner_id, inverse_of: :owner
  has_many :recovery_codes, dependent: :delete_all
  has_many :api_tokens, dependent: :delete_all
  # Append-only: never destroyed with the user (users are soft deleted).
  has_many :staff_audit_events, foreign_key: :staff_user_id, inverse_of: :staff_user, dependent: :restrict_with_exception
  # In-app notifications (Noticed); read them through #visible_notifications.
  has_many :notifications, class_name: "Noticed::Notification", as: :recipient, dependent: :delete_all

  OTP_ISSUER = "JumpStart Pro Plus".freeze
  # Soft-deleted users are anonymised this long after deletion (PurgeDeletedUsersJob).
  PURGE_AFTER = 30.days
  PURGED_EMAIL_DOMAIN = "deleted.invalid".freeze
  # Accept the previous and next 30-second step to allow for clock drift.
  OTP_DRIFT = 30

  encrypts :otp_secret

  # Runs inside the same transaction as the INSERT, so a user never exists
  # without their personal account.
  after_create :create_personal_account_with_membership

  validates :email_address, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: 12 }, allow_nil: true
  validates :password, presence: true, on: :create, unless: :without_password
  validates :password, confirmation: true, allow_nil: true
  validate :password_within_bcrypt_limit

  # Set when creating a user from a GitHub/Google sign-up.
  attr_accessor :without_password

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  scope :active, -> { where(deleted_at: nil) }

  # Operator-only (see lib/tasks/staff.rake): grants or revokes the global
  # staff flag. Never reachable from params.
  def self.set_staff!(email, staff)
    raise ArgumentError, "Usage: bin/rails \"staff:#{staff ? 'grant' : 'revoke'}[email]\"" if email.blank?

    user = active.find_by(email_address: email.to_s.strip.downcase)
    raise ActiveRecord::RecordNotFound, "No user with email #{email}" unless user

    user.update!(staff: staff)
    user
  end

  generates_token_for :password_reset, expires_in: 15.minutes do
    password_salt&.last(10)
  end

  generates_token_for :email_confirmation, expires_in: 24.hours do
    email_address
  end

  # Creates a user (with their personal account) from a provider sign-up:
  # no password, email already verified by the provider.
  def self.create_from_oauth!(email:, provider:, uid:)
    transaction do
      user = create!(email_address: email, without_password: true, email_confirmed_at: Time.current)
      user.connected_accounts.create!(provider: provider, uid: uid, email: email)
      user
    end
  end

  # This user's notifications about accounts they still belong to, plus
  # app-wide staff notifications while they are staff. The notifications
  # page and the bell only read through here, so nobody sees another user's
  # notifications, or ones about an account they've left.
  def visible_notifications
    scope = notifications.joins(:event)
    about_accounts = scope.where(noticed_events: { record_type: "Account", record_id: account_users.select(:account_id) })
    return about_accounts unless staff? && !deleted?

    about_accounts.or(scope.where(noticed_events: { type: ApplicationNotifier::STAFF_NOTIFIERS, record_id: nil }))
  end

  # Email switches per notifier, with defaults for keys never saved.
  def email_preferences
    NotificationPreferences.new(notification_preferences)
  end

  def update_email_preferences!(changes)
    update!(notification_preferences: email_preferences.merge(changes))
  end

  # True when a notification of +notifier+'s kind should also be emailed:
  # the switch is on and the address is a live, confirmed one.
  def email_notification?(notifier)
    !deleted? && email_confirmed? && email_preferences.email?(NotificationPreferences.key_for(notifier))
  end

  def password_set?
    password_digest.present?
  end

  # A user without a password must keep at least one connected account,
  # or they'd have no way left to sign in.
  def can_disconnect?(connected_account)
    password_set? || connected_accounts.where.not(id: connected_account.id).exists?
  end

  def email_confirmed?
    email_confirmed_at.present?
  end

  def deleted?
    deleted_at.present?
  end

  # The email a purged user is left with (see #purge!).
  def self.purged_email_for(id)
    "deleted-#{id}@#{PURGED_EMAIL_DOMAIN}"
  end

  # Users soft deleted more than PURGE_AFTER ago and not yet anonymised.
  def self.purgeable(now: Time.current)
    where(deleted_at: ...(now - PURGE_AFTER)).where.not("email_address LIKE ?", "%@#{PURGED_EMAIL_DOMAIN}")
  end

  def purged?
    deleted? && email_address == self.class.purged_email_for(id)
  end

  # Anonymises a soft-deleted user for good: the row stays (accounts,
  # memberships, audit events and billing records still point at it) but
  # nothing personal or usable for signing in is left. Pay customers,
  # charges and receipts belong to accounts and are kept.
  def purge!
    raise ArgumentError, "only soft-deleted users can be purged" unless deleted?

    transaction do
      sessions.delete_all
      api_tokens.delete_all
      connected_accounts.delete_all
      recovery_codes.delete_all
      notifications.delete_all
      email = self.class.purged_email_for(id)
      update_columns(email_address: email, password_digest: nil, otp_secret: nil, otp_enabled_at: nil,
        notification_preferences: {}, updated_at: Time.current)
      personal_account&.update_columns(name: email, updated_at: Time.current)
    end
  end

  # Users have no name column: the part of their email before the "@".
  def display_name
    email_address.to_s.split("@").first
  end

  def self.generate_otp_secret
    ROTP::Base32.random
  end

  def self.otp_code_valid?(secret, code)
    code = code.to_s.gsub(/\s/, "")
    return false if secret.blank? || !code.match?(/\A\d{6}\z/)

    ROTP::TOTP.new(secret, issuer: OTP_ISSUER).verify(code, drift_behind: OTP_DRIFT, drift_ahead: OTP_DRIFT).present?
  end

  def otp_provisioning_uri(secret)
    ROTP::TOTP.new(secret, issuer: OTP_ISSUER).provisioning_uri(email_address)
  end

  def two_factor_enabled?
    otp_enabled_at.present? && otp_secret.present?
  end

  # Turns two-factor on when +code+ is valid for +secret+ and returns the
  # new plain recovery codes, or nil (nothing changed) when it isn't.
  def enable_two_factor!(secret, code)
    return unless self.class.otp_code_valid?(secret, code)

    transaction do
      update!(otp_secret: secret, otp_enabled_at: Time.current)
      RecoveryCode.regenerate_for(self)
    end
  end

  def disable_two_factor!
    transaction do
      recovery_codes.delete_all
      update!(otp_secret: nil, otp_enabled_at: nil)
    end
  end

  # True for a current TOTP code, or for an unused recovery code (which is
  # then spent and won't work again).
  def verify_two_factor(code)
    return false unless two_factor_enabled?
    return true if self.class.otp_code_valid?(otp_secret, code)

    consume_recovery_code(code)
  end

  # Soft delete: keeps the row so it can be purged later, signs the user
  # out everywhere and frees the email address so it can sign up again.
  def soft_delete!
    transaction do
      sessions.destroy_all
      connected_accounts.delete_all
      api_tokens.not_revoked.update_all(revoked_at: Time.current, updated_at: Time.current)
      update!(deleted_at: Time.current, email_address: "deleted-#{id}@invalid")
      personal_account&.update!(name: email_address)
    end
  end

  private
    def password_within_bcrypt_limit
      return if password.blank? || password.bytesize <= ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED

      errors.add(:password, :password_too_long)
    end

    def consume_recovery_code(code)
      return false if RecoveryCode.normalize(code).length != RecoveryCode::LENGTH

      match = recovery_codes.unused.detect { |recovery_code| recovery_code.matches?(code) }
      match.present? && match.consume!
    end

    def create_personal_account_with_membership
      account = Account.create!(name: email_address, personal: true, owner: self)
      account.account_users.create!(user: self, role: "owner")
    end
end
