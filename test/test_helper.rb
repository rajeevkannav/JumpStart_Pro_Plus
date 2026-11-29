# Coverage must start before the app loads. Each parallel worker records its
# own result under a unique command name and SimpleCov merges them at exit.
require "simplecov"
SimpleCov.start "rails" do
  enable_coverage :line
  # Measured line coverage (see README), rounded down so it cannot regress.
  minimum_coverage 96
end

ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "test_helpers/password_test_helper"
require_relative "test_helpers/session_test_helper"
require_relative "test_helpers/two_factor_test_helper"
require_relative "test_helpers/omniauth_test_helper"
require_relative "test_helpers/billing_test_helper"
require_relative "test_helpers/resend_test_helper"
require_relative "test_helpers/api_test_helper"

OmniAuth.config.test_mode = true

ActiveRecord::FixtureSet.context_class.include PasswordTestHelper

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    parallelize_setup do |worker|
      SimpleCov.command_name "#{SimpleCov.command_name}-#{worker}"
    end

    parallelize_teardown do |_worker|
      SimpleCov.result
    end
    fixtures :all
    include PasswordTestHelper
    include SessionTestHelper
    include TwoFactorTestHelper
    include BillingTestHelper
    include ApiTestHelper

    setup do
      Rails.cache.clear
    end
  end
end
