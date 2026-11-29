# Processes one stored Stripe webhook event (see StripeEvent#process!).
# A failure leaves the event pending, so it is retried when Stripe
# re-delivers it or a later webhook re-queues stale events.
class StripeWebhookJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(stripe_event)
    stripe_event.process!
    StripeEvent.prune
  end
end
