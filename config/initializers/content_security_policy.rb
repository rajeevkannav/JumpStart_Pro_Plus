# Be sure to restart your server when you modify this file.

# App-wide Content Security Policy. Scripts come from this app only; the
# checkout pages (Accounts::CheckoutsController) add Stripe.js from
# https://js.stripe.com, the one third-party script source, plus the frames
# and API hosts Stripe's Embedded Checkout needs.
# See https://guides.rubyonrails.org/security.html#content-security-policy-header
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.base_uri    :self
    policy.font_src    :self, :data
    policy.img_src     :self, :data
    policy.object_src  :none
    policy.script_src  :self
    # Turbo's progress bar and a few style attributes are inline.
    policy.style_src   :self, :unsafe_inline
    policy.connect_src :self
    policy.frame_src   :self
    policy.frame_ancestors :self
  end

  # A fresh nonce per request for any inline <script> Rails or a dev tool
  # (web-console) emits through javascript_tag.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[ script-src ]
end
