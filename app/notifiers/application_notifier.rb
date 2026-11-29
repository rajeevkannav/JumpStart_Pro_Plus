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
  #
  # Once every open transaction has committed (so a rolled-back change never
  # shows up), the new notification is pushed live to the recipient's open
  # pages (NotificationBroadcast).
  def self.notify(account:, recipient:, **params)
    return if account.nil? || recipient.nil? || recipient.deleted?

    event = with(record: account, **params).deliver(recipient, enqueue_job: false)
    ActiveRecord.after_all_transactions_commit { event.broadcast_notifications }
    event
  end

  # Broadcasts each of this event's notifications to its recipient's stream.
  # A failed broadcast never fails the change that caused the notification:
  # the bell is rebuilt from the database on the next page load anyway.
  def broadcast_notifications
    notifications.includes(:recipient).find_each do |notification|
      NotificationBroadcast.new(notification).call
    rescue StandardError => error
      Rails.logger.warn("[notifications] broadcast failed for notification #{notification.id}: #{error.class}")
    end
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
