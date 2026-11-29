# Delivers mail sent with deliver_later. A Resend failure raises, so the job
# is retried with backoff instead of the email being lost.
class MailDeliveryJob < ActionMailer::MailDeliveryJob
  retry_on ResendDelivery::Error, wait: :polynomially_longer, attempts: 5
end
