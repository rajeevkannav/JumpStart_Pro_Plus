# One row per Stripe webhook event received, so a re-delivered event is
# recognised (idempotency) and an event stored but never processed (a job
# lost by the in-process queue) can be picked up again. The payload itself
# is kept in Pay's pay_webhooks table until it has been processed.
class CreateStripeEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :stripe_events, if_not_exists: true do |t|
      t.string :stripe_event_id, null: false
      t.string :event_type, null: false
      # Events with the same key (one subscription, or one customer's invoice
      # payments) are applied in Stripe's order: an older one is skipped.
      t.string :ordering_key
      t.datetime :stripe_created_at, null: false
      t.references :pay_webhook, foreign_key: { on_delete: :nullify }, index: true
      t.datetime :processed_at

      t.timestamps
    end
    add_index :stripe_events, :stripe_event_id, unique: true, if_not_exists: true
    add_index :stripe_events, [ :ordering_key, :stripe_created_at ], if_not_exists: true
    add_index :stripe_events, :processed_at, if_not_exists: true

    # Set by invoice.payment_failed, cleared by invoice.payment_succeeded or
    # when the subscription is deleted. Shows the owner a banner on billing.
    add_column :accounts, :payment_failed_at, :datetime, if_not_exists: true
  end
end
