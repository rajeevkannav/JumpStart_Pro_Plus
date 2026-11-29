module ApplicationHelper
  APP_NAME = "JumpStart Pro Plus".freeze

  # The <title> for every page. Views set it with `content_for :title, "..."`.
  # Hotwire Native apps show the title as the screen title, so inside the apps
  # it is just the page name; browsers also get the product name appended.
  def page_title
    return APP_NAME unless content_for?(:title)
    return content_for(:title) if hotwire_native_app?

    safe_join([ content_for(:title), APP_NAME ], " · ")
  end

  def build_sha
    ENV.fetch("RAILWAY_GIT_COMMIT_SHA", "dev")[0..7]
  end

  def database_status
    ActiveRecord::Base.connection.execute("SELECT 1")
    "Connected"
  rescue StandardError
    "Disconnected"
  end

  def app_environment
    Rails.env
  end
end
