# A Stripe webhook event the app has received (see StripeWebhooksController).
#
#   StripeEvent.receive!(payload)   stores a verified event (idempotent)
#   stripe_event.process!           applies it once, then drops the payload
#
# Receiving stores the payload as a Pay::Webhook before anything is
# processed, then StripeWebhookJob processes it in the background. If that
# job is lost (production runs Active Job in-process), the event stays
# pending and is queued again when Stripe re-delivers it or when any later
# webhook arrives (see .stale). Processing takes a row lock and checks
# processed_at, so the same event applied twice changes nothing.
#
# Rows are tiny and are pruned PRUNE_AFTER after processing, long after
# Stripe stops retrying (3 days).
class StripeEvent < ApplicationRecord
  STALE_AFTER = 5.minutes
  PRUNE_AFTER = 30.days

  belongs_to :pay_webhook, class_name: "Pay::Webhook", optional: true

  validates :stripe_event_id, :event_type, :stripe_created_at, presence: true

  scope :pending, -> { where(processed_at: nil) }
  scope :processed, -> { where.not(processed_at: nil) }
  # Pending for a while: its job was probably lost.
  scope :stale, -> { pending.where(created_at: ...STALE_AFTER.ago) }

  # Stores a verified Stripe event (a Hash parsed from the request body).
  # Returns the StripeEvent; a re-delivered event returns the existing row.
  def self.receive!(payload)
    record = create_or_find_by!(stripe_event_id: payload.fetch("id")) do |event|
      event.event_type = payload.fetch("type")
      event.stripe_created_at = Time.zone.at(payload.fetch("created").to_i)
      event.ordering_key = ordering_key_for(payload)
    end

    record.with_lock do
      if record.pending? && record.pay_webhook.nil?
        webhook = Pay::Webhook.create!(processor: "stripe", event_type: record.event_type, event: payload)
        record.update!(pay_webhook: webhook)
      end
    end
    record
  end

  # Subscription events are ordered per subscription; invoice payment events
  # per customer. Checkout sessions re-read the subscription from Stripe, so
  # they need no ordering.
  def self.ordering_key_for(payload)
    object = payload.dig("data", "object") || {}
    case payload["type"]
    when /\Acustomer\.subscription\./ then "subscription:#{object["id"]}" if object["id"].present?
    when /\Ainvoice\./ then "invoice_payment:#{object["customer"]}" if object["customer"].present?
    when /\Acharge\./ then "charge:#{object["id"]}" if object["id"].present?
    end
  end

  def self.prune
    processed.where(processed_at: ...PRUNE_AFTER.ago).delete_all
  end

  def pending?
    processed_at.nil?
  end

  def processed?
    !pending?
  end

  # Applies the event once. Safe to call again (or concurrently): the row
  # lock and processed_at make every call after the first a no-op.
  def process!(handler: StripeWebhookHandler.new)
    with_lock do
      return false if processed?

      webhook = pay_webhook
      handler.call(webhook.rehydrated_event) if webhook && !superseded?
      update!(processed_at: Time.current, pay_webhook: nil)
      webhook&.destroy!
    end
    true
  end

  # True when a newer event for the same subscription (or the same
  # customer's invoices) has already been applied, so this one is outdated.
  def superseded?
    return false if ordering_key.blank?

    self.class.processed.where(ordering_key: ordering_key).where(stripe_created_at: (stripe_created_at + 1.second)..).where.not(id: id).exists?
  end
end
