require Rails.root.join("lib/resend_delivery").to_s

# Production mail goes over HTTPS through Resend (see lib/resend_delivery.rb).
# Without RESEND_API_KEY it sends nothing and logs one line per skipped email.
ActiveSupport.on_load(:action_mailer) do
  add_delivery_method :resend, ResendDelivery
end
