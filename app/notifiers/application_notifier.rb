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
# and Noticed enqueues no job (production runs Active Job in-process).
#
# In-app notifications are always created. A copy is also emailed through
# NotificationMailer (deliver_later, so Resend in production) when the
# recipient's switch for this notifier is on (User#email_notification?).
class ApplicationNotifier < Noticed::Event
  # Creates one notification for +recipient+ about +account+. Returns the
  # event, or nil when there is no one to notify.
  #
  # Once every open transaction has committed (so a rolled-back change never
  # shows up or emails anyone), the new notification is pushed live to the
  # recipient's open pages (NotificationBroadcast) and emailed if wanted.
  def self.notify(account:, recipient:, **params)
    return if account.nil? || recipient.nil? || recipient.deleted?

    event = with(record: account, **params).deliver(recipient, enqueue_job: false)
    ActiveRecord.after_all_transactions_commit do
      event.broadcast_notifications
      event.email_notifications
    end
    event
  end

  # Emails each of this event's notifications whose recipient wants this
  # kind by email. A failure to enqueue never fails the change itself.
  def email_notifications
    notifications.includes(:recipient).find_each do |notification|
      next unless notification.recipient.is_a?(User) && notification.recipient.email_notification?(self.class)

      NotificationMailer.with(notification: notification).notification.deliver_later
    rescue StandardError => error
      Rails.logger.warn("[notifications] email failed for notification #{notification.id}: #{error.class}")
    end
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

  # Notifiers about the whole app rather than an account. Their events
  # have no record and are visible only to staff (User#visible_notifications).
  STAFF_NOTIFIERS = %w[ DatabaseSizeNotifier ].freeze

  notification_methods do
    # The account this notification is about (the event's record).
    def account
      record if record.is_a?(Account)
    end

    # The label shown above the message (the account's name by default).
    def context_name
      account&.name
    end

    # One sentence shown in the bell dropdown and on /notifications, read
    # from the locale file (notifiers.<name>.*) when it is shown, so it
    # follows the reader's locale and later wording changes.
    def message
      raise NotImplementedError, "#{self.class.name} must define #message"
    end

    # The page the notification links to.
    def url
      account ? account_path(account) : notifications_path
    end
  end
end
