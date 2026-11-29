# Base class for in-app notifications (Noticed v2). Every notification is
# stored in the database only: noticed_events holds one row per event and
# noticed_notifications one row per recipient.
#
#   RoleChangedNotifier.notify(account: account, recipient: user, role: "admin")
#
# The event's record is always the Account it is about, so each
# notification can show its account name and is listed only while the
# recipient still belongs to that account (see User#visible_notifications).
# Params are plain strings and numbers (never records), so a notification
# still renders after the things it mentions are gone.
#
# Delivery is synchronous: the rows are written in the caller's transaction
# and no job is enqueued (there are no other delivery methods, and
# production runs Active Job in-process).
class ApplicationNotifier < Noticed::Event
  # Creates one notification for +recipient+ about +account+. Returns the
  # event, or nil when there is no one to notify.
  def self.notify(account:, recipient:, **params)
    return if account.nil? || recipient.nil? || recipient.deleted?

    with(record: account, **params).deliver(recipient, enqueue_job: false)
  end

  # True when an event of this notifier already carries +key+ = +value+ in
  # its params (used to notify once per Stripe invoice or subscription).
  def self.delivered_for?(key, value)
    where(type: name).where("noticed_events.params ->> ? = ?", key.to_s, value.to_s).exists?
  end

  notification_methods do
    # The account this notification is about (the event's record).
    def account
      record if record.is_a?(Account)
    end

    # One sentence shown in the bell dropdown and on /notifications.
    def message
      raise NotImplementedError, "#{self.class.name} must define #message"
    end

    # The page the notification links to.
    def url
      account ? account_path(account) : notifications_path
    end
  end
end
