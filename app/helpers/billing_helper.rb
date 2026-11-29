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
    return "Free" if plan.free?
    return "Paid" if plan.amount.zero?

    price = number_to_currency(plan.amount / 100.0, unit: currency_symbol(plan.currency), precision: (plan.amount % 100).zero? ? 0 : 2)
    plan.interval.present? ? "#{price} / #{plan.interval}" : price
  end

  # One line on when the subscription renews or ends.
  def subscription_status(subscription)
    return "No subscription. The free plan doesn't renew or expire." unless subscription

    if subscription.on_grace_period?
      "Cancelled. Ends on #{billing_date(subscription.ends_at)}."
    elsif subscription.on_trial?
      "Trial ends on #{billing_date(subscription.trial_ends_at)}."
    elsif subscription.current_period_end.present?
      "Renews on #{billing_date(subscription.current_period_end)}."
    else
      "Renews automatically."
    end
  end

  def billing_date(time)
    time&.to_date&.to_fs(:long)
  end

  private
    def currency_symbol(currency)
      { "usd" => "$", "eur" => "€", "gbp" => "£" }.fetch(currency.to_s.downcase, "#{currency.to_s.upcase} ")
    end
end
