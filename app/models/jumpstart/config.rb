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
        check("Billing", env, Billing::PUBLIC_KEY_ENV, Billing::SECRET_KEY_ENV,
          on: env[Billing::PUBLIC_KEY_ENV].to_s.start_with?(Billing::TEST_PUBLIC_PREFIX) &&
            env[Billing::SECRET_KEY_ENV].to_s.start_with?(Billing::TEST_SECRET_PREFIX),
          hint: "Set #{Billing::PUBLIC_KEY_ENV} and #{Billing::SECRET_KEY_ENV} to Stripe test-mode keys (live keys keep billing off)."),
        check("Stripe webhooks", env, Billing::WEBHOOK_SECRET_ENV,
          hint: "Set #{Billing::WEBHOOK_SECRET_ENV} to the signing secret of the Stripe webhook endpoint."),
        *plan_checks(env),
        check("#{SupportPack::NAME} price", env, SupportPack::PRICE_ENV,
          hint: "Set #{SupportPack::PRICE_ENV} to the Stripe price id of the one-time support pack."),
        *OauthProviders::PROVIDERS.values.map { |provider|
          check("#{provider[:name]} sign-in", env, *provider[:env],
            hint: "Set #{provider[:env].to_sentence} from the #{provider[:name]} OAuth app.")
        },
        check("Email delivery", env, "RESEND_API_KEY", "MAIL_FROM",
          hint: "Set RESEND_API_KEY and MAIL_FROM (a sender on a domain verified in Resend)."),
        check("App host", env, "APP_HOST",
          hint: "Set APP_HOST to the public host name used in email links."),
        check("Solid Queue in Puma", env, "SOLID_QUEUE_IN_PUMA",
          hint: "Set SOLID_QUEUE_IN_PUMA to run jobs inside the web process. Leave it off on the free tier so the app can sleep."),
        check("Active Record encryption keys", env, *ENCRYPTION_ENV,
          hint: "Set #{ENCRYPTION_ENV.to_sentence}. Without them the keys are derived from secret_key_base.")
      ]
    end

    def plan_checks(env)
      Plan.all.select(&:paid?).map do |plan|
        check("#{plan.name} price", env, plan.price_env,
          hint: "Set #{plan.price_env} to the Stripe price id of the #{plan.name} plan.")
      end
    end

    # On when every named variable is non-blank (unless +on+ is given).
    def check(name, env, *env_vars, hint:, on: nil)
      on = env_vars.all? { |var| env[var].present? } if on.nil?
      Check.new(name: name, on: on, hint: hint, env_vars: env_vars.freeze)
    end
  end
end
