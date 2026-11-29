class ApplicationController < ActionController::Base
  include Authentication
  include Impersonation
  include SetCurrentAccount
  include AccountAuthorization
  include RequireSudo
  include RequireStaff
  include SearchIndexing
  allow_browser versions: :modern
end
