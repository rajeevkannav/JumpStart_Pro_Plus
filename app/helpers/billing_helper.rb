module BillingHelper
  # Billing links show only while billing is on (Stripe test keys).
  def billing_enabled?
    Billing.enabled?
  end

  # Whether to show the "Billing" link for +account+: billing is on and the
  # signed-in user owns the account.
  def show_billing_link?(account)
    billing_enabled? && account.present? && account.owner?(Current.user)
  end

  # "$19 / month", "$190 / year", "Free", or "Paid" (a plan with no listed price).
  def plan_price(plan)
    return t("billing.plan_price.free") if plan.free?
    return t("billing.plan_price.paid") if plan.amount.zero?

    price = number_to_currency(plan.amount / 100.0, unit: currency_symbol(plan.currency), precision: (plan.amount % 100).zero? ? 0 : 2)
    plan.interval.present? ? t("billing.plan_price.per_interval", price: price, interval: plan.interval) : price
  end

  # One line on when the subscription renews or ends.
  def subscription_status(subscription)
    return t("billing.subscription_status.none") unless subscription

    if subscription.on_grace_period?
      t("billing.subscription_status.cancels", date: billing_date(subscription.ends_at))
    elsif subscription.on_trial?
      t("billing.subscription_status.trial_ends", date: billing_date(subscription.trial_ends_at))
    elsif subscription.current_period_end.present?
      t("billing.subscription_status.renews_on", date: billing_date(subscription.current_period_end))
    else
      t("billing.subscription_status.renews")
    end
  end

  def billing_date(time)
    time&.to_date&.to_fs(:long)
  end

  # "$19.00", "€190.00": a Pay::Charge's amount in its currency.
  def charge_amount(charge)
    precision = (charge.amount % 100).zero? ? 0 : 2
    number_to_currency(charge.amount / 100.0, unit: currency_symbol(charge.currency || "usd"), precision: precision)
  end

  # What a charge paid for: "Support pack", "Pro monthly subscription", ...
  def charge_description(charge)
    ChargeReceipt.new(charge).description
  end

  # Paid, Pending, Failed, Refunded or Partially refunded.
  def charge_status(charge)
    return t("billing.charge_status.refunded") if charge.full_refund?
    return t("billing.charge_status.partially_refunded") if charge.partial_refund?

    case charge.object.is_a?(Hash) ? charge.object["status"] : nil
    when "failed" then t("billing.charge_status.failed")
    when "pending" then t("billing.charge_status.pending")
    else t("billing.charge_status.paid")
    end
  end

  # Stripe's hosted invoice page for a charge, or nil when the charge has no
  # invoice (or the stored URL isn't a Stripe https URL).
  def charge_invoice_url(charge)
    url = charge.data.is_a?(Hash) ? charge.data.dig("stripe_invoice", "hosted_invoice_url") : nil
    url if url.is_a?(String) && Billing.stripe_url?(url)
  end

  private
    def currency_symbol(currency)
      { "usd" => "$", "eur" => "€", "gbp" => "£" }.fetch(currency.to_s.downcase, "#{currency.to_s.upcase} ")
    end
end
