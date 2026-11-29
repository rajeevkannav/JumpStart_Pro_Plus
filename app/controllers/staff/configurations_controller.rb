# GET /staff/config — read-only view of the app's configuration for staff
# (everyone else gets a 404). Shows names and on/off only, never a value or
# any part of one. There's no form: changes are made with environment
# variables on the host (Railway).
module Staff
  class ConfigurationsController < ApplicationController
    require_staff
    rate_limit to: 60, within: 1.minute

    def show
      @checks = Jumpstart::Config.checks
      @app_name = Jumpstart::Config.app_name
      @support_email = Jumpstart::Config.support_email
      @trial_days = Jumpstart::Config.trial_days
      @features = Jumpstart::Config.features
    end
  end
end
