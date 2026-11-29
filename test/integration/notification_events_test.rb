require "test_helper"

# Each of the four events creates exactly one in-app notification, for the
# right recipient, through the real flows (invitation link, members page,
# Stripe webhooks, Pay subscriptions). Nothing reaches Stripe.
class NotificationEventsTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @acme = accounts(:acme)
  end

  def notifications_of(user, notifier)
    user.notifications.where(type: "#{notifier.name}::Notification")
  end

  def add_member(email, role: "member")
    user = User.create!(email_address: email, password: valid_password, email_confirmed_at: Time.current)
    membership = @acme.account_users.create!(user: user, role: role)
    [ user, membership ]
  end

  # --- Invitation accepted -------------------------------------------------

  test "accepting an invitation notifies the inviter once, and nobody else" do
    invitee = User.create!(email_address: "invitee@example.com", password: valid_password, email_confirmed_at: Time.current)
    invitation = @acme.invitations.create!(email_address: invitee.email_address, invited_by: @owner)

    sign_in_as invitee
    assert_difference -> { Noticed::Notification.count }, 1 do
      get invitation_acceptance_path(invitation.token)
    end
    assert_redirected_to current_account_path

    notification = notifications_of(@owner, InvitationAcceptedNotifier).sole
    assert_equal @acme, notification.account
    assert_equal "invitee@example.com accepted your invitation to join Acme.", notification.message
    assert_equal account_path(@acme), notification.url
    assert_empty invitee.notifications

    # The used link can't notify again.
    assert_no_difference -> { Noticed::Notification.count } do
      get invitation_acceptance_path(invitation.token)
    end
  end

  test "an inviter who has left the account isn't notified" do
    inviter, membership = add_member("inviter@example.com", role: "admin")
    invitee = User.create!(email_address: "invitee@example.com", password: valid_password)
    invitation = @acme.invitations.create!(email_address: invitee.email_address, invited_by: inviter)
    @acme.remove_member!(membership)

    assert invitation.accept!(invitee)
    assert_empty inviter.notifications
    assert_equal 0, Noticed::Notification.count
  end

  # --- Role changed --------------------------------------------------------

  test "changing a member's role notifies that member once" do
    member, membership = add_member("member@example.com")

    sign_in_as @owner
    post account_switch_path(@acme)
    assert_difference -> { Noticed::Notification.count }, 1 do
      patch account_member_role_path(membership), params: { role: "admin" }
    end
    assert_redirected_to account_members_path

    notification = notifications_of(member, RoleChangedNotifier).sole
    assert_equal "Your role in Acme is now admin.", notification.message
    assert_equal @acme, notification.account
    assert_empty @owner.notifications

    # Setting the same role again changes nothing and notifies nobody.
    assert_no_difference -> { Noticed::Notification.count } do
      patch account_member_role_path(membership), params: { role: "admin" }
    end
  end

  test "a refused role change notifies nobody" do
    sign_in_as @owner
    post account_switch_path(@acme)
    assert_no_difference -> { Noticed::Notification.count } do
      patch account_member_role_path(account_users(:acme_owner)), params: { role: "member" }
    end
  end

  # --- Payment failed ------------------------------------------------------

  test "invoice.payment_failed notifies the account owner once per invoice" do
    enable_stripe_webhooks
    admin, _ = add_member("billing-admin@example.com", role: "admin")
    customer = stripe_customer_for(@acme)
    subscription = stripe_subscription(customer: customer, plan_id: "pro_monthly")
    deliver_stripe_event(stripe_event("customer.subscription.created", subscription, created: 1.day.ago))
    invoice = stripe_invoice(customer: customer, subscription_id: subscription["id"])

    assert_difference -> { notifications_of(@owner, PaymentFailedNotifier).count }, 1 do
      deliver_stripe_event(stripe_event("invoice.payment_failed", invoice, created: 1.hour.ago))
    end
    notification = notifications_of(@owner, PaymentFailedNotifier).sole
    assert_equal @acme, notification.account
    assert_match "payment for Acme failed", notification.message
    assert_equal account_billing_path(@acme), notification.url
    assert_empty admin.notifications

    # Stripe retrying the same invoice doesn't notify again.
    assert_no_difference -> { Noticed::Notification.count } do
      deliver_stripe_event(stripe_event("invoice.payment_failed", invoice))
    end
  end

  test "another tenant's failed payment never notifies this owner" do
    enable_stripe_webhooks
    globex = accounts(:globex)
    customer = stripe_customer_for(globex)
    subscription = stripe_subscription(customer: customer, plan_id: "pro_monthly")
    deliver_stripe_event(stripe_event("customer.subscription.created", subscription, created: 1.day.ago))

    deliver_stripe_event(stripe_event("invoice.payment_failed", stripe_invoice(customer: customer, subscription_id: subscription["id"])))

    assert_equal 1, notifications_of(users(:two), PaymentFailedNotifier).count
    assert_empty notifications_of(@owner, PaymentFailedNotifier)
  end

  # --- Subscription started ------------------------------------------------

  test "a new subscription notifies the account owner once, however often it syncs" do
    enable_stripe_webhooks
    member, _ = add_member("sub-member@example.com")
    customer = stripe_customer_for(@acme)
    subscription = stripe_subscription(customer: customer, plan_id: "pro_monthly")

    assert_difference -> { Noticed::Notification.count }, 1 do
      deliver_stripe_event(stripe_event("customer.subscription.created", subscription, created: 2.minutes.ago))
      deliver_stripe_event(stripe_event("customer.subscription.updated", subscription, created: 1.minute.ago))
    end

    notification = notifications_of(@owner, SubscriptionStartedNotifier).sole
    assert_equal "Acme is now subscribed to the #{Plan.find("pro_monthly").name} plan.", notification.message
    assert_equal account_billing_path(@acme), notification.url
    assert_empty member.notifications
  end

  test "an incomplete subscription notifies only once it becomes active" do
    enable_stripe_webhooks
    customer = stripe_customer_for(@acme)
    subscription = stripe_subscription(customer: customer, plan_id: "pro_monthly", status: "incomplete")

    deliver_stripe_event(stripe_event("customer.subscription.created", subscription, created: 2.minutes.ago))
    assert_empty notifications_of(@owner, SubscriptionStartedNotifier)

    deliver_stripe_event(stripe_event("customer.subscription.updated", subscription.merge("status" => "active"), created: 1.minute.ago))
    assert_equal 1, notifications_of(@owner, SubscriptionStartedNotifier).count
  end

  test "subscribing through checkout notifies the owner once" do
    enable_billing
    assert_difference -> { notifications_of(@owner, SubscriptionStartedNotifier).count }, 1 do
      subscribe_with_fake_processor(@acme, "pro_monthly")
    end
    assert_equal @acme, notifications_of(@owner, SubscriptionStartedNotifier).sole.account
  end
end
