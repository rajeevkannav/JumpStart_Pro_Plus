class Session < ApplicationRecord
  SUDO_DURATION = 15.minutes
  IMPERSONATION_DURATION = 30.minutes

  belongs_to :user
  # The account selected in this session (nil = the user's personal account).
  belongs_to :account, optional: true
  # The staff member acting as +user+ in this session (nil = a real sign-in).
  belongs_to :impersonator, class_name: "User", optional: true

  validate :account_is_one_of_the_users
  validates :impersonation_expires_at, presence: true, if: :impersonated?

  # Sessions the user started themselves (impersonations are hidden from them).
  scope :not_impersonated, -> { where(impersonator_id: nil) }

  # A fresh sign-in counts as sudo; an impersonation never does.
  before_create { self.sudo_at ||= Time.current unless impersonated? }

  # Starts a session for +user+ in which +impersonator+ acts as them,
  # ending after IMPERSONATION_DURATION.
  def self.start_impersonation!(user:, impersonator:, user_agent:, ip_address:)
    user.sessions.create!(impersonator: impersonator, impersonation_expires_at: IMPERSONATION_DURATION.from_now,
      user_agent: user_agent, ip_address: ip_address)
  end

  def impersonated?
    impersonator_id.present?
  end

  def impersonation_expired?
    impersonated? && (impersonation_expires_at.nil? || impersonation_expires_at <= Time.current)
  end

  # Sudo is never granted in an impersonated session, so every
  # sudo-protected action stays out of the staff member's reach.
  def sudo?
    !impersonated? && sudo_at.present? && sudo_at > SUDO_DURATION.ago
  end

  def sudo!
    return false if impersonated?

    update!(sudo_at: Time.current)
  end

  # The account this session works in. The stored id is only ever resolved
  # through the user's own memberships, so a stale or foreign id (membership
  # removed, tampered row) falls back to the personal account.
  def current_account
    (account_id && user.accounts.find_by(id: account_id)) || user.personal_account
  end

  private
    def account_is_one_of_the_users
      return if account_id.nil? || !will_save_change_to_account_id?
      return if user&.accounts&.exists?(id: account_id)

      errors.add(:account, "must be an account you belong to")
    end
end
