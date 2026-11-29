# Daily (config/recurring.yml): anonymises users soft deleted more than
# User::PURGE_AFTER ago (see User#purge!). Each user is purged in its own
# transaction, in batches, and purged users no longer match
# User.purgeable, so running it again changes nothing.
class PurgeDeletedUsersJob < ApplicationJob
  queue_as :background

  BATCH_SIZE = 100

  # Returns the number of users purged.
  def perform
    purged = 0
    User.purgeable.find_each(batch_size: BATCH_SIZE) do |user|
      user.purge!
      purged += 1
    end
    Rails.logger.info("[purge_deleted_users] purged=#{purged}") if purged.positive?
    purged
  end
end
