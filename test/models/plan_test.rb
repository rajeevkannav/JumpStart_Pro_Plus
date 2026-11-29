require "test_helper"

class PlanTest < ActiveSupport::TestCase
  setup do
    @account = accounts(:acme)
  end

  test "lists free, pro monthly and pro yearly from config/plans.yml" do
    assert_equal %w[ free pro_monthly pro_yearly ], Plan.all.map(&:id)
    assert Plan.free.free?
    assert_not Plan.free.paid?
    assert Plan.find("pro_monthly").paid?
    assert_nil Plan.find("enterprise")
  end

  test "paid plans read their price ids from env" do
    enable_billing
    assert_equal ENV["STRIPE_PRICE_PRO_MONTHLY"], Plan.find("pro_monthly").price_id
    assert_equal ENV["STRIPE_PRICE_PRO_YEARLY"], Plan.find("pro_yearly").price_id
    assert_nil Plan.free.price_id
  end

  test "all plans are available when every price id is set" do
    enable_billing
    assert_equal %w[ free pro_monthly pro_yearly ], Plan.available.map(&:id)
  end

  test "a paid plan without its price env var is hidden, not an error" do
    enable_billing(prices: %w[ STRIPE_PRICE_PRO_YEARLY ])
    assert_equal %w[ free pro_yearly ], Plan.available.map(&:id)

    ENV["STRIPE_PRICE_PRO_YEARLY"] = ""
    assert_equal %w[ free ], Plan.available.map(&:id)
  end

  test "find_by_price_id matches paid plans only" do
    enable_billing
    assert_equal Plan.find("pro_yearly"), Plan.find_by_price_id(ENV["STRIPE_PRICE_PRO_YEARLY"])
    assert_nil Plan.find_by_price_id("price_unknown")
    assert_nil Plan.find_by_price_id(nil)
    assert_nil Plan.find_by_price_id("")
  end

  test "an account without a subscription is on free" do
    assert_equal Plan.free, Plan.for(@account)
    assert_equal Plan.free, @account.current_plan
    assert_nil @account.active_subscription
  end

  test "an account with an active fake-processor subscription is on that plan" do
    enable_billing
    subscription = subscribe_with_fake_processor(@account, "pro_monthly")

    assert_equal subscription, @account.active_subscription
    assert_equal Plan.find("pro_monthly"), @account.current_plan
  end

  test "a cancelled subscription keeps the plan until it ends, then falls back to free" do
    enable_billing
    subscription = subscribe_with_fake_processor(@account, "pro_yearly")
    subscription.update!(ends_at: 1.week.from_now)
    assert_equal Plan.find("pro_yearly"), @account.current_plan

    subscription.update!(ends_at: 1.minute.ago)
    assert_equal Plan.free, @account.current_plan
  end

  test "an active subscription to an unlisted price is a paid plan, not free" do
    enable_billing
    subscribe_with_fake_processor(@account, "pro_monthly")
    ENV.delete("STRIPE_PRICE_PRO_MONTHLY")

    plan = @account.current_plan
    assert_not plan.free?
    assert_equal "Custom plan", plan.name
  end

  test "subscriptions belong to their own account only" do
    enable_billing
    subscribe_with_fake_processor(accounts(:globex), "pro_monthly")

    assert_equal Plan.free, @account.current_plan
    assert_equal Plan.find("pro_monthly"), accounts(:globex).current_plan
  end

  test "the account is the Pay customer with the owner's email" do
    customer = @account.set_payment_processor(:fake_processor, allow_fake: true)

    assert_equal @account, customer.owner
    assert_equal users(:one).email_address, customer.email
    assert_equal "Acme", customer.customer_name
  end

  test "the billing email follows the owner" do
    @account.account_users.create!(user: users(:two), role: "member")
    @account.transfer_ownership_to!(users(:two))

    assert_equal users(:two).email_address, @account.reload.email
  end
end
