# One email on/off switch per notifier, e.g. { "role_changed" => false }.
# Empty means "use the defaults" (see NotificationPreferences), so existing
# users need no backfill.
class AddNotificationPreferencesToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :notification_preferences, :jsonb, default: {}, null: false, if_not_exists: true
  end
end
