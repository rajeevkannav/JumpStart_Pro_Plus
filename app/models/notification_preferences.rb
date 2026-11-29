# A user's email switches, one per notifier, stored in
# users.notification_preferences as { "role_changed" => true, ... }. A key
# that isn't stored falls back to its default, so existing users (and new
# notifiers) need no backfill. In-app notifications are always on; these
# switches only decide whether a copy is also emailed.
class NotificationPreferences
  # The label and description shown in settings come from the locale file
  # (notification_preferences.<key>.label / .description).
  Type = Data.define(:key, :email_by_default) do
    def label = I18n.t("notification_preferences.#{key}.label")
    def description = I18n.t("notification_preferences.#{key}.description")
  end

  TYPES = [
    Type.new("payment_failed", true),
    Type.new("role_changed", true),
    Type.new("invitation_accepted", false),
    Type.new("subscription_started", false)
  ].freeze

  KEYS = TYPES.map(&:key).freeze

  BOOLEAN = ActiveModel::Type::Boolean.new

  # "RoleChangedNotifier" (or the class) => "role_changed".
  def self.key_for(notifier)
    name = notifier.is_a?(Class) ? notifier.name : notifier.to_s
    name.delete_suffix("::Notification").delete_suffix("Notifier").underscore
  end

  def initialize(stored)
    @stored = stored.is_a?(Hash) ? stored.stringify_keys : {}
  end

  def email?(key)
    key = key.to_s
    type = TYPES.find { |t| t.key == key }
    return false unless type
    return BOOLEAN.cast(@stored[key]) == true if @stored.key?(key)

    type.email_by_default
  end

  # Every known switch with its effective value.
  def to_h
    KEYS.index_with { |key| email?(key) }
  end

  # Stored hash after applying +changes+ (only known keys, cast to booleans;
  # keys not given keep their current value).
  def merge(changes)
    changes = changes.to_h.stringify_keys.slice(*KEYS)
    to_h.merge(changes.transform_values { |value| BOOLEAN.cast(value) == true })
  end
end
