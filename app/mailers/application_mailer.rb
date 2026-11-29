# Subjects come from the locale files through default_i18n_subject
# (<mailer_name>.<action>.subject, e.g. user_mailer.email_confirmation.subject),
# and mailer views use lazy lookups under the same keys.
class ApplicationMailer < ActionMailer::Base
  DEFAULT_FROM = "JumpStart <onboarding@resend.dev>".freeze

  def self.default_from = ENV["MAIL_FROM"].presence || DEFAULT_FROM

  default from: -> { ApplicationMailer.default_from }
  layout "mailer"

  # deliver_later jobs retry when Resend fails (see MailDeliveryJob).
  self.delivery_job = MailDeliveryJob
end
