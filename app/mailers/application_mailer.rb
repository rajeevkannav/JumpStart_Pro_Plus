class ApplicationMailer < ActionMailer::Base
  DEFAULT_FROM = "JumpStart <onboarding@resend.dev>".freeze

  def self.default_from = ENV["MAIL_FROM"].presence || DEFAULT_FROM

  default from: -> { ApplicationMailer.default_from }
  layout "mailer"

  # deliver_later jobs retry when Resend fails (see MailDeliveryJob).
  self.delivery_job = MailDeliveryJob
end
