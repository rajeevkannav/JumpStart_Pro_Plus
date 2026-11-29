# Warns every active staff user that the database has reached the size
# threshold (see DatabaseSizeWatchdogJob). Unlike account notifiers it has
# no record: it is listed only while the recipient is still staff (see
# User#visible_notifications) and is never emailed.
class DatabaseSizeNotifier < ApplicationNotifier
  # Staff hear about it at most once in this window.
  QUIET_PERIOD = 1.day

  required_params :size_mb, :threshold_mb

  # Notifies staff unless they were already told within QUIET_PERIOD.
  # Returns the event, or nil when nobody was notified.
  def self.notify_staff(size_bytes:, threshold_mb:)
    return if where(created_at: QUIET_PERIOD.ago..).exists?

    recipients = User.active.where(staff: true).to_a
    return if recipients.empty?

    event = with(size_mb: (size_bytes / 1.megabyte.to_f).round(1), threshold_mb: threshold_mb.to_i)
      .deliver(recipients, enqueue_job: false)
    ActiveRecord.after_all_transactions_commit { event.broadcast_notifications }
    event
  end

  notification_methods do
    def context_name
      I18n.t("notifiers.database_size.context")
    end

    def message
      I18n.t("notifiers.database_size.message", size_mb: params[:size_mb], threshold_mb: params[:threshold_mb])
    end

    def url
      staff_dashboard_path
    end
  end
end
