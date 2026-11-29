# The "Support pack": a fixed one-time purchase paid with Stripe Embedded
# Checkout (mode: payment). Its Stripe price id comes from
# STRIPE_PRICE_SUPPORT_PACK, read from ENV on every call; without it (or
# while billing is off) the pack is hidden and its pages answer 404.
#
# Checkout tags the payment with metadata product=support_pack and the
# description "Support pack", so its charge (and receipt) can be named.
module SupportPack
  PRICE_ENV = "STRIPE_PRICE_SUPPORT_PACK".freeze
  PRODUCT = "support_pack".freeze
  NAME = "Support pack".freeze
  DESCRIPTION = "A one-time payment for priority help from our team. Not a subscription: it never renews.".freeze

  module_function

  def price_id
    ENV[PRICE_ENV].presence
  end

  def available?
    Billing.enabled? && price_id.present?
  end

  # True for a Pay::Charge paid for a support pack.
  def charge?(charge)
    metadata = charge.metadata.is_a?(Hash) ? charge.metadata : {}
    object = charge.object.is_a?(Hash) ? charge.object : {}
    metadata["product"] == PRODUCT || object["description"] == NAME
  end
end
