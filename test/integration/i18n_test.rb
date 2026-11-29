require "test_helper"

# User-facing strings in the app shell, authentication and settings screens
# live in config/locales/en.yml. These tests pin the locale setup and
# document how "no hard-coded English" is checked: a static scan of the
# in-scope views and controllers.
class I18nTest < ActionDispatch::IntegrationTest
  VIEW_GLOBS = %w[
    app/views/layouts/application.html.erb
    app/views/shared/*.html.erb
    app/views/sessions/**/*.html.erb
    app/views/sudos/*.html.erb
    app/views/registrations/*.html.erb
    app/views/passwords/*.html.erb
    app/views/invitation_acceptances/*.html.erb
    app/views/settings/**/*.html.erb
  ].freeze

  CONTROLLER_GLOBS = %w[
    app/controllers/sessions_controller.rb
    app/controllers/sessions/*.rb
    app/controllers/sudos_controller.rb
    app/controllers/registrations_controller.rb
    app/controllers/passwords_controller.rb
    app/controllers/email_confirmations_controller.rb
    app/controllers/invitation_acceptances_controller.rb
    app/controllers/concerns/impersonation.rb
    app/controllers/settings/*.rb
  ].freeze

  def self.files(globs) = globs.flat_map { |glob| Dir[Rails.root.join(glob)] }.sort

  test "English is the only and default locale" do
    assert_equal [ :en ], I18n.available_locales
    assert_equal :en, I18n.default_locale
  end

  test "the html lang attribute comes from I18n.locale" do
    get new_session_url
    assert_select "html[lang=?]", I18n.locale.to_s
  end

  test "missing translations raise in views and controllers" do
    assert Rails.application.config.i18n.raise_on_missing_translations

    assert_raises(I18n::MissingTranslationData) { ActionView::Base.empty.t("i18n_test.no_such_key") }
    assert_raises(I18n::MissingTranslationData) { ApplicationController.new.t("i18n_test.no_such_key") }
  end

  test "pages show their text from the locale file" do
    get new_session_url
    assert_select "h1", I18n.t("sessions.new.heading")
    assert_select "title", /\A#{Regexp.escape(I18n.t("sessions.new.title"))}/
    assert_select "footer", /#{Regexp.escape(I18n.t("app_name"))}\. All rights reserved\./

    sign_in_as users(:one)
    get settings_sessions_url
    assert_select "h1", I18n.t("settings.sessions.index.heading")
    assert_select "nav a", I18n.t("layouts.application.sessions")
  end

  test "flash messages come from the locale file" do
    post session_url, params: { email_address: users(:one).email_address, password: wrong_password }
    assert_equal I18n.t("flashes.sessions.invalid_credentials"), flash[:alert]
  end

  test "every explicit key used by the in-scope controllers exists" do
    keys = self.class.files(CONTROLLER_GLOBS).flat_map { |path| File.read(path).scan(/\bt\("([a-z0-9_.]+)"/).flatten }
    assert_not_empty keys
    keys.uniq.each { |key| assert I18n.exists?(key, :en), "missing translation #{key}" }
  end

  test "in-scope views have no hard-coded English" do
    offenders = self.class.files(VIEW_GLOBS).flat_map do |path|
      source = File.read(path).gsub(/<%#.*?%>/m, "")
      erb_code = source.scan(/<%=?(.*?)-?%>/m).flatten
      markup = source.gsub(/<%.*?%>/m, " ")

      found = []
      # Text between tags (ignoring entities like &middot;).
      text = markup.gsub(/<!--.*?-->/m, " ").gsub(/<[^>]*>/m, " ").gsub(/&[a-z]+;/i, " ")
      found.concat(text.scan(/[A-Za-z][A-Za-z' ]*/).map(&:strip).reject(&:empty?))
      # Text in user-facing attributes.
      found.concat(markup.scan(/\b(?:aria-label|placeholder|title|alt)="([^"]*[A-Za-z][^"]*)"/).flatten)
      # Capitalised words in string literals inside ERB (CSS classes and
      # HTML attribute values are lower case).
      erb_code.each do |code|
        literals = code.scan(/"((?:[^"\\]|\\.)*)"/).flatten
        found.concat(literals.grep(/\b[A-Z][a-z]+/))
      end

      found.map { |string| "#{path.delete_prefix("#{Rails.root}/")}: #{string}" }
    end

    assert_empty offenders, "Move these strings into config/locales/en.yml"
  end

  test "in-scope controllers set no hard-coded flash messages or errors" do
    offenders = self.class.files(CONTROLLER_GLOBS).flat_map do |path|
      File.readlines(path).each_with_index.filter_map do |line, index|
        next unless line.match?(/\b(?:alert|notice|error):\s*"|flash(?:\.now)?\[:\w+\]\s*=\s*"/)

        "#{path.delete_prefix("#{Rails.root}/")}:#{index + 1}: #{line.strip}"
      end
    end

    assert_empty offenders, "Use t(\"flashes...\") instead"
  end
end
