require "test_helper"

# POST /pay/webhooks/stripe: signed test-mode events keep subscriptions in
# sync. Payloads are signed with a random test secret; nothing calls Stripe.
class StripeWebhooksTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @acme = accounts(:acme)
  end

  # --- Endpoint availability ----------------------------------------------

  test "404 with no Stripe env vars" do
    post_stripe_event({ "id" => "evt_x" }, signature: "t=1,v1=0")
    assert_response :not_found
  end

  test "404 with live keys, even with a webhook secret" do
    use_live_stripe_keys
    ENV[Billing::WEBHOOK_SECRET_ENV] = "whsec_#{SecureRandom.alphanumeric(24)}"

    post_stripe_event(stripe_event("customer.subscription.created", {}))
    assert_response :not_found
  end

  test "404 with test keys but no webhook secret" do
    enable_billing

    post_stripe_event({ "id" => "evt_x" }, signature: "t=1,v1=0")
    assert_response :not_found
  end

  # --- Signatures -----------------------------------------------------------

  test "a missing signature gets 400 and changes nothing" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    event = stripe_event("customer.subscription.created", stripe_subscription(customer: customer))

    assert_no_changes -> { [ Pay::Webhook.count, StripeEvent.count, Pay::Subscription.count ] } do
      perform_enqueued_jobs { post_stripe_event(event, signature: nil) }
    end
    assert_response :bad_request
    assert_no_enqueued_jobs
  end

  test "invalid signatures get 400 and change nothing" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    event = stripe_event("customer.subscription.created", stripe_subscription(customer: customer))
    payload = event.to_json
    other_secret = "whsec_#{SecureRandom.alphanumeric(32)}"

    bad_signatures = [
      "garbage",
      stripe_signature(payload, secret: other_secret),                  # wrong secret
      stripe_signature(payload.sub("active", "trialing")),              # signed a different body
      stripe_signature(payload, timestamp: 10.minutes.ago)              # replayed outside tolerance
    ]

    assert_no_changes -> { [ Pay::Webhook.count, StripeEvent.count, Pay::Subscription.count ] } do
      bad_signatures.each do |signature|
        perform_enqueued_jobs { post_stripe_event(payload, signature: signature) }
        assert_response :bad_request
      end
    end
    assert_nil @acme.reload.active_subscription
  end

  test "a signed body that isn't JSON gets 400" do
    enable_stripe_webhooks
    post_stripe_event("not json")
    assert_response :bad_request
    assert_equal 0, StripeEvent.count
  end

  test "an oversized body gets 413 and changes nothing" do
    enable_stripe_webhooks
    post_stripe_event("x" * (StripeWebhooksController::MAX_PAYLOAD_BYTES + 1))
    assert_response :content_too_large
    assert_equal 0, StripeEvent.count
  end

  # --- Storing before processing -----------------------------------------

  test "the event is stored as a Pay::Webhook before it is processed" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    event = stripe_event("customer.subscription.created", stripe_subscription(customer: customer))

    assert_enqueued_with(job: StripeWebhookJob) { post_stripe_event(event) }
    assert_response :ok

    stored = StripeEvent.find_by!(stripe_event_id: event["id"])
    assert stored.pending?
    assert_equal "stripe", stored.pay_webhook.processor
    assert_equal "customer.subscription.created", stored.pay_webhook.event_type
    assert_equal event["id"], stored.pay_webhook.event["id"]
    assert_nil @acme.reload.active_subscription, "nothing applied until the job runs"

    perform_enqueued_jobs
    assert stored.reload.processed?
    assert_nil stored.pay_webhook
    assert_equal 0, Pay::Webhook.count, "the payload is dropped once applied"
    assert_equal "Pro monthly", @acme.reload.current_plan.name
  end

  test "a lost job is recovered when Stripe re-delivers the event" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    event = stripe_event("customer.subscription.created", stripe_subscription(customer: customer))

    post_stripe_event(event)
    clear_enqueued_jobs # the in-process queue died with the job
    assert_nil @acme.reload.active_subscription

    deliver_stripe_event(event)
    assert_response :ok
    assert_equal "Pro monthly", @acme.reload.current_plan.name
    assert StripeEvent.find_by!(stripe_event_id: event["id"]).processed?
  end

  test "a lost job is recovered when any later webhook arrives" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    subscription = stripe_subscription(customer: customer)

    post_stripe_event(stripe_event("customer.subscription.created", subscription))
    clear_enqueued_jobs

    travel (StripeEvent::STALE_AFTER + 1.minute) do
      invoice = stripe_invoice(customer: customer, subscription_id: subscription["id"], status: "paid")
      deliver_stripe_event(stripe_event("invoice.payment_succeeded", invoice))
    end

    assert_equal "Pro monthly", @acme.reload.current_plan.name
    assert_equal 0, StripeEvent.pending.count
  end

  test "a failing handler leaves the event pending for a later retry" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    event = stripe_event("customer.subscription.created", stripe_subscription(customer: customer))
    post_stripe_event(event)
    stored = StripeEvent.find_by!(stripe_event_id: event["id"])

    failing = Object.new
    def failing.call(_event) = raise(Pay::Stripe::Error, "Stripe is down")
    assert_raises(Pay::Stripe::Error) { stored.process!(handler: failing) }

    assert stored.reload.pending?
    assert stored.pay_webhook, "the payload is kept"
    assert stored.process!
    assert_equal "Pro monthly", @acme.reload.current_plan.name
  end

  # --- Idempotency ----------------------------------------------------------

  test "replaying an event is a no-op" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    event = stripe_event("customer.subscription.created", stripe_subscription(customer: customer))
    deliver_stripe_event(event)
    subscription = @acme.reload.active_subscription
    updated_at = subscription.updated_at

    travel 1.minute do
      assert_no_enqueued_jobs { post_stripe_event(event) }
      assert_response :ok
    end
    assert_equal 1, @acme.pay_subscriptions.count
    assert_equal updated_at, subscription.reload.updated_at
    assert_equal 1, StripeEvent.where(stripe_event_id: event["id"]).count
  end

  test "processing the same stored event twice changes nothing" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    event = stripe_event("invoice.payment_failed",
      stripe_invoice(customer: customer, subscription_id: subscribe_on_stripe(customer)["id"]))
    post_stripe_event(event)
    stored = StripeEvent.find_by!(stripe_event_id: event["id"])

    assert stored.process!
    failed_at = @acme.reload.payment_failed_at
    @acme.update!(payment_failed_at: nil) # e.g. a later success cleared it

    assert_not stored.process!
    assert_nil @acme.reload.payment_failed_at
    assert failed_at
  end

  test "an older event arriving after a newer one is skipped" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    subscription = stripe_subscription(customer: customer, plan_id: "pro_monthly")
    yearly = subscription.merge("items" => stripe_subscription(customer: customer, plan_id: "pro_yearly")["items"])

    deliver_stripe_event(stripe_event("customer.subscription.updated", yearly, created: 1.minute.ago))
    deliver_stripe_event(stripe_event("customer.subscription.created", subscription, created: 5.minutes.ago))

    assert_equal "Pro yearly", @acme.reload.current_plan.name
    assert_equal 1, @acme.pay_subscriptions.count
  end

  # --- Handled events -------------------------------------------------------

  test "checkout.session.completed syncs the session's subscription" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    subscription = stripe_subscription(customer: customer, plan_id: "pro_yearly")
    fake_checkout.stripe_subscriptions[subscription["id"]] = subscription

    deliver_stripe_event(stripe_event("checkout.session.completed",
      stripe_checkout_session(customer: customer, subscription_id: subscription["id"])))

    assert_response :ok
    assert_equal "Pro yearly", @acme.reload.current_plan.name
    assert_equal subscription["id"], @acme.active_subscription.processor_id
  end

  test "checkout.session.completed for another account's reference is ignored" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    subscription = stripe_subscription(customer: customer)
    fake_checkout.stripe_subscriptions[subscription["id"]] = subscription

    session = stripe_checkout_session(customer: customer, subscription_id: subscription["id"],
      client_reference_id: accounts(:globex).id.to_s)
    deliver_stripe_event(stripe_event("checkout.session.completed", session))

    assert_response :ok
    assert_nil @acme.reload.active_subscription
    assert_nil accounts(:globex).reload.active_subscription
  end

  test "customer.subscription.created and updated keep the plan and period in sync" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    period_end = 30.days.from_now
    subscription = stripe_subscription(customer: customer, plan_id: "pro_monthly", period_end: period_end)

    deliver_stripe_event(stripe_event("customer.subscription.created", subscription, created: 2.minutes.ago))
    assert_equal "Pro monthly", @acme.reload.current_plan.name
    assert_equal period_end.to_i, @acme.active_subscription.current_period_end.to_i

    yearly = stripe_subscription(customer: customer, plan_id: "pro_yearly", id: subscription["id"], period_end: 1.year.from_now)
    deliver_stripe_event(stripe_event("customer.subscription.updated", yearly))
    assert_equal "Pro yearly", @acme.reload.current_plan.name
    assert_equal 1, @acme.pay_subscriptions.count
  end

  test "a cancelled subscription moves the account back to free after its period ends" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    period_end = 10.days.from_now
    subscription = stripe_subscription(customer: customer, period_end: period_end)
    deliver_stripe_event(stripe_event("customer.subscription.created", subscription, created: 1.minute.ago))

    cancelled = subscription.merge("cancel_at_period_end" => true, "canceled_at" => Time.current.to_i)
    deliver_stripe_event(stripe_event("customer.subscription.updated", cancelled))

    assert_equal "Pro monthly", @acme.reload.current_plan.name, "paid until the period ends"
    assert @acme.active_subscription.on_grace_period?
    sign_in_as @owner
    get account_billing_path(@acme)
    assert_match "Cancels on #{period_end.to_date.to_fs(:long)}", response.body

    travel_to period_end + 1.minute do
      assert_equal "Free", @acme.reload.current_plan.name

      ended = cancelled.merge("status" => "canceled", "ended_at" => period_end.to_i)
      deliver_stripe_event(stripe_event("customer.subscription.deleted", ended))
      assert_response :ok
      assert_equal "canceled", @acme.pay_subscriptions.sole.status
      assert_equal "Free", @acme.reload.current_plan.name
    end
  end

  test "customer.subscription.deleted ends the subscription right away" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    subscription = subscribe_on_stripe(customer)
    @acme.update!(payment_failed_at: 1.day.ago)

    ended = subscription.merge("status" => "canceled", "ended_at" => Time.current.to_i)
    deliver_stripe_event(stripe_event("customer.subscription.deleted", ended))

    assert_equal "Free", @acme.reload.current_plan.name
    assert_nil @acme.payment_failed_at, "no failed-payment banner once it's over"
  end

  test "invoice.payment_failed shows a payment failed banner to the owner" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    subscription = subscribe_on_stripe(customer)

    deliver_stripe_event(stripe_event("invoice.payment_failed",
      stripe_invoice(customer: customer, subscription_id: subscription["id"])))

    assert @acme.reload.payment_failed_at
    sign_in_as @owner
    get account_billing_path(@acme)
    assert_response :success
    assert_select "section[role=alert] h2", "Payment failed"
    assert_includes response.parsed_body.text, "couldn't charge the card for #{@acme.name}"
  end

  test "invoice.payment_succeeded clears the banner" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    subscription = subscribe_on_stripe(customer)

    deliver_stripe_event(stripe_event("invoice.payment_failed",
      stripe_invoice(customer: customer, subscription_id: subscription["id"]), created: 1.hour.ago))
    deliver_stripe_event(stripe_event("invoice.payment_succeeded",
      stripe_invoice(customer: customer, subscription_id: subscription["id"], status: "paid")))
    assert_nil @acme.reload.payment_failed_at

    sign_in_as @owner
    get account_billing_path(@acme)
    assert_select "h2", text: "Payment failed", count: 0
  end

  test "an older payment failure arriving after a success doesn't bring the banner back" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    subscription = subscribe_on_stripe(customer)

    deliver_stripe_event(stripe_event("invoice.payment_succeeded",
      stripe_invoice(customer: customer, subscription_id: subscription["id"], status: "paid")))
    deliver_stripe_event(stripe_event("invoice.payment_failed",
      stripe_invoice(customer: customer, subscription_id: subscription["id"]), created: 1.hour.ago))

    assert_nil @acme.reload.payment_failed_at
  end

  test "a failed first payment of an unknown subscription shows no banner" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)

    deliver_stripe_event(stripe_event("invoice.payment_failed",
      stripe_invoice(customer: customer, subscription_id: stripe_id("sub"))))

    assert_response :ok
    assert_nil @acme.reload.payment_failed_at
  end

  # --- Charges (invoices) --------------------------------------------------

  test "charge.succeeded records the charge and it shows under invoices" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    charge = stripe_charge(customer: customer, amount: 1900, created: Time.zone.local(2026, 11, 2, 12))

    deliver_stripe_event(stripe_event("charge.succeeded", charge))
    assert_response :ok
    recorded = @acme.pay_charges.sole
    assert_equal charge["id"], recorded.processor_id
    assert_equal 1900, recorded.amount

    sign_in_as @owner
    get account_billing_path(@acme)
    assert_select "section[aria-labelledby=invoices-heading] li", text: /#{Regexp.escape(Date.new(2026, 11, 2).to_fs(:long))}.*\$19.*Paid/m
  end

  test "charge.refunded updates the same charge" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    charge = stripe_charge(customer: customer, amount: 1900, created: 1.hour.ago)
    deliver_stripe_event(stripe_event("charge.succeeded", charge, created: 1.hour.ago))

    deliver_stripe_event(stripe_event("charge.refunded", charge.merge("amount_refunded" => 1900, "refunded" => true)))
    assert_equal 1900, @acme.pay_charges.sole.amount_refunded

    sign_in_as @owner
    get account_billing_path(@acme)
    assert_select "section[aria-labelledby=invoices-heading] li", text: /Refunded/
  end

  test "a charge for an unknown Stripe customer is ignored" do
    enable_stripe_webhooks
    stranger = Pay::Stripe::Customer.new(processor: "stripe", processor_id: stripe_id("cus"), owner: @acme)

    assert_no_difference -> { Pay::Charge.count } do
      deliver_stripe_event(stripe_event("charge.succeeded", stripe_charge(customer: stranger)))
    end
    assert_response :ok
  end

  test "a charge for one account's customer never shows on another account" do
    enable_stripe_webhooks
    stripe_customer_for(@acme)
    globex = accounts(:globex)
    deliver_stripe_event(stripe_event("charge.succeeded", stripe_charge(customer: stripe_customer_for(globex), amount: 55_500)))

    assert_equal 1, globex.pay_charges.count
    assert_empty @acme.pay_charges
    sign_in_as @owner
    get account_billing_path(@acme)
    assert_no_match "$555", response.body
  end

  # --- Receipt emails -----------------------------------------------------

  test "charge.succeeded emails the PDF receipt to the billing email" do
    enable_stripe_webhooks
    ActionMailer::Base.deliveries.clear
    customer = stripe_customer_for(@acme)

    deliver_stripe_event(stripe_event("charge.succeeded", stripe_charge(customer: customer, amount: 4900).merge("description" => SupportPack::NAME)))
    assert_response :ok

    mail = ActionMailer::Base.deliveries.sole
    assert_equal [ @owner.email_address ], mail.to
    assert_match "$49.00", mail.subject
    assert_equal "application/pdf", mail.attachments.sole.mime_type
    assert_match "Support pack", mail.text_part.body.to_s
    assert_match "Visa ending in 4242", mail.text_part.body.to_s
    assert @acme.pay_charges.sole.receipt_emailed_at
  end

  test "the receipt email is sent once per charge, however often Stripe delivers it" do
    enable_stripe_webhooks
    ActionMailer::Base.deliveries.clear
    customer = stripe_customer_for(@acme)
    charge = stripe_charge(customer: customer, created: 1.minute.ago)
    event = stripe_event("charge.succeeded", charge, created: 1.minute.ago)

    deliver_stripe_event(event)
    deliver_stripe_event(event)
    # A second event for the same charge (a new event id).
    deliver_stripe_event(stripe_event("charge.succeeded", charge))
    deliver_stripe_event(stripe_event("charge.refunded", charge.merge("amount_refunded" => 500, "refunded" => true)))

    assert_equal 1, ActionMailer::Base.deliveries.size
    assert_equal 1, @acme.pay_charges.count
  end

  test "each successful charge gets its own receipt email" do
    enable_stripe_webhooks
    ActionMailer::Base.deliveries.clear
    customer = stripe_customer_for(@acme)

    deliver_stripe_event(stripe_event("charge.succeeded", stripe_charge(customer: customer)))
    deliver_stripe_event(stripe_event("charge.succeeded", stripe_charge(customer: customer)))

    assert_equal 2, ActionMailer::Base.deliveries.size
  end

  test "failed charges and unknown customers get no receipt email" do
    enable_stripe_webhooks
    ActionMailer::Base.deliveries.clear
    customer = stripe_customer_for(@acme)
    stranger = Pay::Stripe::Customer.new(processor: "stripe", processor_id: stripe_id("cus"), owner: @acme)

    deliver_stripe_event(stripe_event("charge.failed", stripe_charge(customer: customer, status: "failed")))
    deliver_stripe_event(stripe_event("charge.succeeded", stripe_charge(customer: stranger)))

    assert_empty ActionMailer::Base.deliveries
  end

  test "a receipt goes only to the billing email of the charge's own account" do
    enable_stripe_webhooks
    ActionMailer::Base.deliveries.clear
    stripe_customer_for(@acme)
    globex = accounts(:globex)

    deliver_stripe_event(stripe_event("charge.succeeded", stripe_charge(customer: stripe_customer_for(globex))))

    assert_equal [ globex.owner.email_address ], ActionMailer::Base.deliveries.sole.to
    assert_not_equal globex.owner.email_address, @owner.email_address
  end

  # --- Ignored events ---------------------------------------------------

  test "unhandled event types are acknowledged and not stored" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)

    post_stripe_event(stripe_event("customer.updated", { "id" => customer.processor_id, "object" => "customer" }))
    assert_response :ok
    assert_equal 0, StripeEvent.count
    assert_equal 0, Pay::Webhook.count
  end

  test "live-mode events are acknowledged and ignored" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)

    post_stripe_event(stripe_event("customer.subscription.created", stripe_subscription(customer: customer), livemode: true))
    assert_response :ok
    assert_equal 0, StripeEvent.count
    assert_no_enqueued_jobs
  end

  test "events for a Stripe customer the app doesn't know change nothing" do
    enable_stripe_webhooks
    stranger = Pay::Stripe::Customer.new(processor: "stripe", processor_id: stripe_id("cus"), owner: @acme)

    assert_no_difference -> { Pay::Subscription.count } do
      deliver_stripe_event(stripe_event("customer.subscription.created", stripe_subscription(customer: stranger)))
    end
    assert_response :ok
    assert StripeEvent.sole.processed?
  end

  # --- Cross-tenant isolation ---------------------------------------------

  test "an event for one account's customer never changes another account" do
    enable_stripe_webhooks
    acme_customer = stripe_customer_for(@acme)
    globex = accounts(:globex)
    globex_customer = stripe_customer_for(globex)
    globex_subscription = subscribe_on_stripe(globex_customer, plan_id: "pro_yearly")

    deliver_stripe_event(stripe_event("invoice.payment_failed",
      stripe_invoice(customer: globex_customer, subscription_id: globex_subscription["id"])))

    assert globex.reload.payment_failed_at
    assert_nil @acme.reload.payment_failed_at
    assert_equal "Pro yearly", globex.current_plan.name
    assert_equal "Free", @acme.current_plan.name
    assert_empty acme_customer.subscriptions

    # Acme's owner sees neither Globex's plan nor its banner.
    sign_in_as @owner
    get account_billing_path(@acme)
    assert_select "h2", text: "Payment failed", count: 0
    get account_billing_path(globex)
    assert_response :not_found
  end

  test "a subscription event naming another account's subscription id can't move it" do
    enable_stripe_webhooks
    acme_customer = stripe_customer_for(@acme)
    globex = accounts(:globex)
    globex_subscription = subscribe_on_stripe(stripe_customer_for(globex), plan_id: "pro_yearly")

    # Same subscription id, but sent for Acme's customer.
    hijack = stripe_subscription(customer: acme_customer, id: globex_subscription["id"], status: "canceled", ended_at: Time.current)
    deliver_stripe_event(stripe_event("customer.subscription.deleted", hijack))

    assert_equal "Pro yearly", globex.reload.current_plan.name
    assert_equal "active", globex.pay_subscriptions.sole.status
  end

  # --- Banner authorization -------------------------------------------------

  test "admins and members never see the payment failed banner (billing is 404)" do
    enable_stripe_webhooks
    @acme.update!(payment_failed_at: 1.hour.ago)
    admin = User.create!(email_address: "webhook-admin@example.com", password: valid_password)
    member = User.create!(email_address: "webhook-member@example.com", password: valid_password)
    @acme.account_users.create!(user: admin, role: "admin")
    @acme.account_users.create!(user: member, role: "member")

    [ admin, member ].each do |user|
      sign_in_as user
      post account_switch_path(@acme)
      get account_billing_path(@acme)
      assert_response :not_found
      assert_select "#payment-failed-heading", count: 0
      delete session_path
    end
  end

  private
    # An active subscription for +customer+, applied through a webhook.
    def subscribe_on_stripe(customer, plan_id: "pro_monthly")
      subscription = stripe_subscription(customer: customer, plan_id: plan_id)
      deliver_stripe_event(stripe_event("customer.subscription.created", subscription, created: 1.day.ago))
      subscription
    end
end
