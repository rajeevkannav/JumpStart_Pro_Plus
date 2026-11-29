# A tenant. Every user has exactly one personal account (created with the
# user, see User#create_personal_account) and may belong to other accounts
# through AccountUser memberships. Tenant-owned data must be reached through
# Current.account.<association>, never with an unscoped Model.find.
class Account < ApplicationRecord
  TEAM_ACCOUNT_LIMIT = 10

  # The account (not the user) is the billing customer; the owner's email is
  # the billing email. Only the owner manages billing.
  pay_customer

  belongs_to :owner, class_name: "User"
  has_many :account_users, dependent: :destroy
  has_many :users, through: :account_users
  has_many :sessions, dependent: :nullify
  has_many :invitations, class_name: "AccountInvitation", dependent: :delete_all
  # In-app notifications about this account (see ApplicationNotifier).
  has_many :notification_events, class_name: "Noticed::Event", as: :record, dependent: :destroy

  validates :name, presence: true, length: { maximum: 100 }
  validates :owner_id, uniqueness: { conditions: -> { where(personal: true) } }, if: :personal?
  validate :within_team_account_limit, on: :create, unless: :personal?

  before_destroy :prevent_personal_account_deletion

  def owner?(user)
    user.present? && owner_id == user.id
  end

  def role_for(user)
    account_users.find_by(user: user)&.role
  end

  # Billing email for Pay (Pay::Customer#email delegates here).
  def email
    owner&.email_address
  end

  # The newest active (or trialing / in its grace period) subscription of
  # this account's current Pay customers, or nil.
  def active_subscription
    pay_subscriptions.active.where(pay_customers: { deleted_at: nil }).order(created_at: :desc).first
  end

  def current_plan
    Plan.for(self)
  end

  # Removes a membership (an owner removing someone, or a member leaving).
  # The owner can't be removed: ownership must be transferred first. Any of
  # the removed user's sessions working in this account fall back to their
  # personal account.
  def remove_member!(membership)
    raise ArgumentError, "membership belongs to another account" unless membership.account_id == id
    raise MembershipError, I18n.t("account_membership_errors.owner_cannot_leave") if membership.user_id == owner_id

    transaction do
      membership.destroy!
      sessions.where(user_id: membership.user_id).update_all(account_id: nil, updated_at: Time.current)
    end
  end

  # Switches a membership between "member" and "admin". The owner's own role
  # can't change here and nobody becomes "owner" this way: that's
  # transfer_ownership_to!. The member is notified (RoleChangedNotifier) only
  # when their role actually changes.
  def change_role!(membership, role)
    raise ArgumentError, "membership belongs to another account" unless membership.account_id == id
    raise MembershipError, I18n.t("account_membership_errors.invalid_role") unless AccountUser::ASSIGNABLE_ROLES.include?(role.to_s)
    raise MembershipError, I18n.t("account_membership_errors.owner_role_fixed") if membership.user_id == owner_id
    return if membership.role == role.to_s

    transaction do
      membership.update!(role: role.to_s)
      RoleChangedNotifier.notify(account: self, recipient: membership.user, role: membership.role)
    end
  end

  # Makes another existing member the owner. owner_id and both roles change
  # in one transaction; the previous owner stays on as a member.
  def transfer_ownership_to!(new_owner)
    raise MembershipError, I18n.t("account_membership_errors.personal_not_transferable") if personal?

    transaction do
      lock!
      raise MembershipError, I18n.t("account_membership_errors.already_owner") if new_owner.id == owner_id
      raise MembershipError, I18n.t("account_membership_errors.cannot_own") if new_owner.deleted?

      new_membership = account_users.lock.find_by(user_id: new_owner.id)
      raise MembershipError, I18n.t("account_membership_errors.not_a_member") unless new_membership
      if new_owner.owned_accounts.where(personal: false).count >= TEAM_ACCOUNT_LIMIT
        raise MembershipError, I18n.t("account_membership_errors.team_account_limit", email: new_owner.email_address, limit: TEAM_ACCOUNT_LIMIT)
      end

      account_users.where(user_id: owner_id).update_all(role: "member", updated_at: Time.current)
      new_membership.update!(role: "owner")
      update!(owner: new_owner)
    end
  end

  class MembershipError < StandardError; end

  private
    def within_team_account_limit
      return unless owner
      return if owner.owned_accounts.where(personal: false).count < TEAM_ACCOUNT_LIMIT

      errors.add(:base, :team_account_limit, limit: TEAM_ACCOUNT_LIMIT)
    end

    def prevent_personal_account_deletion
      return unless personal?

      errors.add(:base, :personal_not_deletable)
      throw :abort
    end
end
