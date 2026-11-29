require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module JumpstartProPlus
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    # oauth_providers.rb is required by config/initializers/omniauth.rb
    # (it's middleware, so it must not be reloaded). billing.rb is required by
    # config/initializers/pay.rb, which reads it while booting. resend_delivery.rb
    # (an Action Mailer delivery method) is required by config/initializers/resend.rb.
    config.autoload_lib(ignore: %w[assets tasks oauth_providers.rb billing.rb resend_delivery.rb])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Mission Control Jobs, mounted at /staff/jobs. These must be set here,
    # not in config/initializers: the engine reads them before initializers
    # run. Its controllers inherit from Staff::JobsBaseController, which
    # requires global staff and 404s for everyone else, so Mission Control's
    # own HTTP basic auth is off and no credentials are configured for it.
    # It reads jobs straight from the Solid Queue tables in the primary
    # database; it never starts a worker or polls in the background.
    # English only for now (no locale switcher); <html lang> follows I18n.locale.
    config.i18n.available_locales = [ :en ]
    config.i18n.default_locale = :en

    config.mission_control.jobs.base_controller_class = "Staff::JobsBaseController"
    config.mission_control.jobs.http_basic_auth_enabled = false
    config.mission_control.jobs.adapters = [ :solid_queue ]
  end
end
