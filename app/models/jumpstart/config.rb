# App configuration as staff see it on /staff/config.
#
#   Jumpstart::Config.app_name        non-secret defaults from config/jumpstart.yml
#   Jumpstart::Config.checks          one Check per piece of setup: its name,
#                                     whether it's on, and what turns it on
#
# A check only ever records on/off and the *names* of the env vars involved,
# never a value, prefix or length, so nothing secret can reach a page. ENV
# is read on every call (never cached); tests can pass their own hash.
module Jumpstart
  module Config
    CONFIG_PATH = Rails.root.join("config/jumpstart.yml")

    Check = Data.define(:name, :on, :hint, :env_vars) do
      alias_method :on?, :on

      def key
        name.parameterize
      end
    end

    ENCRYPTION_ENV = %w[
      ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY
      ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY
      ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT
    ].freeze

    module_function

    def settings
      YAML.safe_load_file(CONFIG_PATH).to_h
    end

    def app_name
      settings["app_name"].to_s
    end

    def support_email
      settings["support_email"].to_s
    end

    def trial_days
      settings["trial_days"].to_i
    end

    # { "announcements" => true, ... }
    def features
      settings.fetch("features", {}).to_h.transform_values { |value| value == true }
    end

    def checks(env = ENV)
      [
        check(text(:billing), env, Billing::PUBLIC_KEY_ENV, Billing::SECRET_KEY_ENV,
          on: env[Billing::PUBLIC_KEY_ENV].to_s.start_with?(Billing::TEST_PUBLIC_PREFIX) &&
            env[Billing::SECRET_KEY_ENV].to_s.start_with?(Billing::TEST_SECRET_PREFIX),
          hint: text(:billing_hint, public_key: Billing::PUBLIC_KEY_ENV, secret_key: Billing::SECRET_KEY_ENV)),
        check(text(:webhooks), env, Billing::WEBHOOK_SECRET_ENV,
          hint: text(:webhooks_hint, env: Billing::WEBHOOK_SECRET_ENV)),
        *plan_checks(env),
        check(text(:price, name: I18n.t("support_pack.name")), env, SupportPack::PRICE_ENV,
          hint: text(:support_pack_hint, env: SupportPack::PRICE_ENV)),
        *OauthProviders::PROVIDERS.values.map { |provider|
          check(text(:oauth, provider: provider[:name]), env, *provider[:env],
            hint: text(:oauth_hint, env: provider[:env].to_sentence, provider: provider[:name]))
        },
        check(text(:email), env, "RESEND_API_KEY", "MAIL_FROM", hint: text(:email_hint)),
        check(text(:app_host), env, "APP_HOST", hint: text(:app_host_hint)),
        check(text(:solid_queue), env, "SOLID_QUEUE_IN_PUMA", hint: text(:solid_queue_hint)),
        check(text(:encryption), env, *ENCRYPTION_ENV,
          hint: text(:encryption_hint, env: ENCRYPTION_ENV.to_sentence))
      ]
    end

    def plan_checks(env)
      Plan.all.select(&:paid?).map do |plan|
        check(text(:price, name: plan.name), env, plan.price_env,
          hint: text(:plan_hint, env: plan.price_env, plan: plan.name))
      end
    end

    # A check's name or hint from the locale file (jumpstart_config.checks).
    def text(key, **values)
      I18n.t(key, scope: "jumpstart_config.checks", **values)
    end

    # On when every named variable is non-blank (unless +on+ is given).
    def check(name, env, *env_vars, hint:, on: nil)
      on = env_vars.all? { |var| env[var].present? } if on.nil?
      Check.new(name: name, on: on, hint: hint, env_vars: env_vars.freeze)
    end
  end
end
