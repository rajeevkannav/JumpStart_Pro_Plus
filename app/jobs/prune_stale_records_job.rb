# Daily (config/recurring.yml): deletes rows nobody needs any more, so the
# free-tier database stays small. Every step deletes in batches and only
# touches rows past their cut-off, so running it again changes nothing.
#
#   invitations    expired or accepted more than 30 days ago
#   API tokens     revoked or expired more than 90 days ago
#   notifications  read and older than 90 days (and events left with none)
#   Stripe events  processed more than 90 days ago
#   impersonations sessions whose impersonation expired more than a day
#                  ago; each is logged as impersonation.expired when its
#                  impersonator is still staff
class PruneStaleRecordsJob < ApplicationJob
  queue_as :background

  BATCH_SIZE = 500
  INVITATIONS_AFTER = 30.days
  API_TOKENS_AFTER = 90.days
  NOTIFICATIONS_AFTER = 90.days
  STRIPE_EVENTS_AFTER = 90.days
  IMPERSONATIONS_AFTER = 1.day

  # Returns a Hash of how many rows each step deleted.
  def perform
    now = Time.current
    counts = {
      invitations: prune(stale_invitations(now)),
      api_tokens: prune(stale_api_tokens(now)),
      notifications: prune(stale_notifications(now)),
      notification_events: prune(empty_notification_events(now)),
      stripe_events: prune(StripeEvent.processed.where(processed_at: ...(now - STRIPE_EVENTS_AFTER))),
      impersonations: end_abandoned_impersonations(now)
    }
    Rails.logger.info("[prune_stale_records] #{counts.map { |k, v| "#{k}=#{v}" }.join(" ")}")
    counts
  end

  private
    def stale_invitations(now)
      cutoff = now - INVITATIONS_AFTER
      AccountInvitation.where(expires_at: ...cutoff).or(AccountInvitation.where(accepted_at: ...cutoff))
    end

    def stale_api_tokens(now)
      cutoff = now - API_TOKENS_AFTER
      ApiToken.where(revoked_at: ...cutoff).or(ApiToken.where(expires_at: ...cutoff))
    end

    def stale_notifications(now)
      Noticed::Notification.where.not(read_at: nil).where(created_at: ...(now - NOTIFICATIONS_AFTER))
    end

    # Events whose notifications have all been pruned (or purged).
    def empty_notification_events(now)
      Noticed::Event.where(created_at: ...(now - NOTIFICATIONS_AFTER))
        .where.not(id: Noticed::Notification.select(:event_id))
    end

    def prune(scope)
      deleted = 0
      scope.in_batches(of: BATCH_SIZE) { |batch| deleted += batch.delete_all }
      deleted
    end

    def end_abandoned_impersonations(now)
      ended = 0
      Session.where.not(impersonator_id: nil).where(impersonation_expires_at: ...(now - IMPERSONATIONS_AFTER))
        .includes(:user, :impersonator).find_each(batch_size: BATCH_SIZE) do |session|
        Session.transaction do
          staff = session.impersonator
          if staff&.staff?
            StaffAuditEvent.record!(staff: staff, action: "impersonation.expired", target: session.user, request: nil,
              metadata: { "impersonated_email" => session.user.email_address, "ended_by" => "prune_stale_records" })
          end
          session.destroy!
        end
        ended += 1
      end
      ended
    end
end
