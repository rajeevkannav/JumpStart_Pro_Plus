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
