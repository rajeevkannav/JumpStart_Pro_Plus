# Stripe's webhook endpoint (Pay's path, served by the app).
#
#   POST /pay/webhooks/stripe
#
# - 404 unless billing is enabled (Stripe test keys) and
#   STRIPE_WEBHOOK_SECRET is set, so the endpoint doesn't exist otherwise.
# - 400 for a missing or invalid Stripe-Signature (or an unparsable body);
#   nothing is stored.
# - A verified event of a handled type is stored (StripeEvent + Pay::Webhook)
#   before it is processed by StripeWebhookJob, then answered 200. Other
#   types, and live-mode events (billing is test mode only), get 200 and are
#   ignored. A re-delivered event is never applied twice.
#
# No session, cookies or CSRF token: Stripe authenticates with the
# signature alone (ActionController::API).
class StripeWebhooksController < ActionController::API
  MAX_PAYLOAD_BYTES = 512.kilobytes
  STALE_EVENTS_PER_REQUEST = 10

  before_action :require_webhook_secret

  def create
    payload = request.body.read(MAX_PAYLOAD_BYTES + 1).to_s
    return head(:content_too_large) if payload.bytesize > MAX_PAYLOAD_BYTES

    event = ::Stripe::Webhook.construct_event(payload, request.headers["Stripe-Signature"].to_s, Billing.webhook_secret)

    if event.livemode
      Rails.logger.warn("[Billing] Ignored a live-mode Stripe event (test mode only).")
    elsif StripeWebhookHandler.handles?(event.type)
      stripe_event = StripeEvent.receive!(JSON.parse(payload))
      StripeWebhookJob.perform_later(stripe_event) if stripe_event.pending?
      requeue_stale_events(except: stripe_event)
    end

    head :ok
  rescue ::Stripe::SignatureVerificationError, JSON::ParserError
    head :bad_request
  end

  private
    def require_webhook_secret
      head :not_found unless Billing.webhooks_enabled?
    end

    # Recovers events whose job was lost (e.g. the process restarted).
    def requeue_stale_events(except:)
      StripeEvent.stale.where.not(id: except.id).order(:id).limit(STALE_EVENTS_PER_REQUEST).each do |stale|
        StripeWebhookJob.perform_later(stale)
      end
    end
end
