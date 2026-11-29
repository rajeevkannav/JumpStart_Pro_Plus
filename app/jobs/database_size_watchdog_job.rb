# Hourly (config/recurring.yml): reads the database size and, at or above
# DATABASE_SIZE_WARN_MB (default 400; Neon's free tier stops at 512 MB),
# sends staff an in-app notification, at most once a day (see
# DatabaseSizeNotifier). Below the threshold it does nothing.
#
# +size_bytes+ and +threshold_mb+ default to the live values; tests pass
# them in.
class DatabaseSizeWatchdogJob < ApplicationJob
  queue_as :background

  # Returns the notifier event when staff were notified, else nil.
  def perform(size_bytes: nil, threshold_mb: nil)
    size_bytes ||= DatabaseStats.size_bytes
    threshold_mb ||= DatabaseStats.warn_threshold_mb
    return if size_bytes < threshold_mb * 1.megabyte

    Rails.logger.warn("[database_size] #{size_bytes / 1.megabyte} MB is at or above #{threshold_mb} MB")
    DatabaseSizeNotifier.notify_staff(size_bytes: size_bytes, threshold_mb: threshold_mb)
  end
end
