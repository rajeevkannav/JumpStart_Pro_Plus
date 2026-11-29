# Path configuration for the Hotwire Native iOS and Android apps, served at
# /configurations/ios_v1.json and /configurations/android_v1.json.
#
# Both platforms are built from the same RULES so they stay in sync; only the
# platform-specific keys differ (Android's `uri` for its fragment destinations,
# iOS's `modal_style`). Rules are applied in order and later matches win, so
# the catch-all comes first and the more specific rules follow.
#
# See https://native.hotwired.dev/reference/path-configuration
class HotwireNativeConfiguration
  PLATFORMS = %w[ ios android ].freeze
  VERSION = "v1".freeze

  # Pages that stay ordinary pushes on the navigation stack.
  DEFAULT_PATTERNS = %w[
    ^/$
    ^/account$
    ^/notifications$
    ^/whats_new$
  ].freeze

  # Sign-in, sign-up, two-factor, sudo and settings forms open as modals.
  MODAL_PATTERNS = %w[
    /new$
    /edit$
    ^/session/new$
    ^/session/two_factor$
    ^/registration/new$
    ^/passwords/new$
    ^/sudo/new$
    ^/settings/.*
  ].freeze

  # Stripe checkout/billing portal and OAuth providers leave the app.
  EXTERNAL_PATTERNS = %w[
    ^/accounts/[^/]+/checkout/new$
    ^/accounts/[^/]+/support_pack/new$
    ^/accounts/[^/]+/billing_portal$
    ^/auth/.*
  ].freeze

  RULES = [
    { patterns: [ ".*" ], kind: :default, properties: { "context" => "default", "pull_to_refresh_enabled" => true } },
    { patterns: MODAL_PATTERNS, kind: :modal, properties: { "context" => "modal", "pull_to_refresh_enabled" => false } },
    { patterns: DEFAULT_PATTERNS, kind: :default, properties: { "context" => "default", "presentation" => "default", "pull_to_refresh_enabled" => true } },
    { patterns: EXTERNAL_PATTERNS, kind: :external, properties: { "context" => "default", "presentation" => "none", "open_externally" => true } }
  ].freeze

  PLATFORM_PROPERTIES = {
    "ios" => {
      default: {},
      modal: { "modal_style" => "large" },
      external: { "view_controller" => "safari" }
    },
    "android" => {
      default: { "uri" => "hotwire://fragment/web" },
      modal: { "uri" => "hotwire://fragment/web/modal/sheet" },
      external: { "uri" => "hotwire://fragment/web" }
    }
  }.freeze

  # "ios_v1" / "android_v1" => configuration, or nil for anything else.
  def self.find(name)
    platform, version = name.to_s.split("_", 2)
    new(platform) if PLATFORMS.include?(platform) && version == VERSION
  end

  attr_reader :platform

  def initialize(platform)
    raise ArgumentError, "unknown platform: #{platform}" unless PLATFORMS.include?(platform)

    @platform = platform
  end

  def as_json(*)
    {
      "settings" => {},
      "rules" => RULES.map do |rule|
        {
          "patterns" => rule[:patterns].dup,
          "properties" => rule[:properties].merge(PLATFORM_PROPERTIES.fetch(platform).fetch(rule[:kind]))
        }
      end
    }
  end
end
