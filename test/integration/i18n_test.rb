require "test_helper"

# Every user-facing string lives in config/locales/*.yml. These tests pin the
# locale setup, check that pages, flashes, emails, notifications and
# validation messages read their text from the locale files, and document
# how "no hard-coded English" is checked: a static scan of every view,
# controller, helper, mailer and notifier.
class I18nTest < ActionDispatch::IntegrationTest
  # Every HTML and plain-text template (JSON, XML and the PWA manifest carry
  # data, not prose).
  VIEW_GLOBS = %w[ app/views/**/*.html.erb app/views/**/*.text.erb ].freeze

  # API controllers answer machine-readable error codes, not English.
  CONTROLLER_GLOBS = %w[ app/controllers/**/*.rb ].freeze
  CONTROLLER_EXCLUDES = %w[ app/controllers/api/ ].freeze

  # Ruby that produces user-facing text. DocsHelper holds API code samples.
  RUBY_TEXT_GLOBS = %w[ app/helpers/*.rb app/mailers/*.rb app/notifiers/*.rb ].freeze
  RUBY_TEXT_EXCLUDES = %w[ app/helpers/docs_helper.rb ].freeze

  # Ruby and templates that look up translations.
  KEY_SOURCE_GLOBS = %w[ app/**/*.rb app/views/**/*.erb ].freeze

  def self.files(globs, excludes: [])
    globs.flat_map { |glob| Dir[Rails.root.join(glob)] }.uniq.sort
      .reject { |path| excludes.any? { |prefix| relative(path).start_with?(prefix) } }
  end

  def self.relative(path) = path.delete_prefix("#{Rails.root}/")

  # "app/views/accounts/billings/_form.html.erb" => "accounts.billings.form",
  # the scope Rails uses for a lazy t(".key") in that template.
  def self.lazy_scope(path)
    relative(path).delete_prefix("app/views/").sub(/\..*\z/, "").split("/")
      .map { |part| part.delete_prefix("_") }.join(".")
  end

  test "English is the only and default locale" do
    assert_equal [ :en ], I18n.available_locales
    assert_equal :en, I18n.default_locale
  end

  test "the html lang attribute comes from I18n.locale" do
    get new_session_url
    assert_select "html[lang=?]", I18n.locale.to_s
  end

  test "missing translations raise in views, controllers, models and mailers" do
    assert Rails.application.config.i18n.raise_on_missing_translations

    assert_raises(I18n::MissingTranslationData) { ActionView::Base.empty.t("i18n_test.no_such_key") }
    assert_raises(I18n::MissingTranslationData) { ApplicationController.new.t("i18n_test.no_such_key") }
    assert_raises(I18n::MissingTranslationData) { I18n.t("i18n_test.no_such_key") }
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

  test "home and API reference pages show their text from the locale file" do
    get root_url
    assert_select "h1", I18n.t("pages.home.heading", app_name: I18n.t("app_name"))
    assert_select "a", I18n.t("pages.home.sign_up")

    get api_docs_url
    assert_select "h1", I18n.t("docs.api.heading")
    assert_select "h2", I18n.t("docs.api.errors.heading")
    assert_includes response.parsed_body.text.squish, I18n.t("docs.api.endpoints.get_me")
  end

  test "account pages show their text from the locale file" do
    sign_in_as users(:one)

    get accounts_url
    assert_select "h1", I18n.t("accounts.index.heading")
    assert_select "a", I18n.t("accounts.index.new_team_account")

    post account_switch_url(accounts(:acme))
    assert_equal I18n.t("flashes.accounts.switches.switched", account: accounts(:acme).name), flash[:notice]

    get account_members_url
    assert_select "h1", I18n.t("accounts.members.index.heading")
    assert_select "a", I18n.t("accounts.members.index.transfer_ownership")
    assert_select "p", I18n.t("account_roles.owner")

    get account_invitations_url
    assert_select "h1", I18n.t("accounts.invitations.index.heading")
    assert_select "p", I18n.t("accounts.invitations.index.empty")
  end

  test "notification pages show their text from the locale file" do
    sign_in_as users(:one)

    get notifications_url
    assert_select "h1", I18n.t("notifications.index.heading")
    assert_select "p", I18n.t("notifications.index.empty")

    get whats_new_url
    assert_select "h1", I18n.t("whats_new.show.heading")
  end

  test "staff pages show their text from the locale file" do
    users(:one).update!(staff: true)
    sign_in_as users(:one)

    get staff_dashboard_url
    assert_select "h1", I18n.t("staff.dashboard.show.heading")
    assert_select "nav[aria-label=?] a", I18n.t("staff.dashboard.show.tools"), text: I18n.t("staff.dashboard.show.audit_log")

    get staff_users_url
    assert_select "h1", I18n.t("staff.users.index.heading")

    get staff_user_url(users(:two))
    assert_select "button", I18n.t("staff.users.show.impersonate", email: users(:two).email_address)

    get staff_configuration_url
    assert_select "h2", I18n.t("staff.configurations.show.checks_heading")
    assert_select "p", I18n.t("jumpstart_config.checks.email")
  end

  test "flash messages come from the locale file" do
    post session_url, params: { email_address: users(:one).email_address, password: wrong_password }
    assert_equal I18n.t("flashes.sessions.invalid_credentials"), flash[:alert]

    sign_in_as users(:one)
    patch mark_all_read_notifications_url
    assert_equal I18n.t("flashes.notifications.all_marked_read"), flash[:notice]
  end

  test "notifier messages are read from the locale file" do
    account = accounts(:acme)
    notification = RoleChangedNotifier.notify(account: account, recipient: users(:two), role: "admin").notifications.sole
    assert_equal I18n.t("notifiers.role_changed.admin", account: account.name), notification.message

    notification = PaymentFailedNotifier.notify_owner(account, invoice_id: "in_i18n").notifications.sole
    assert_equal I18n.t("notifiers.payment_failed.message", account: account.name), notification.message

    notification = InvitationAcceptedNotifier.notify(account: account, recipient: users(:one), member_email: "new@example.com").notifications.sole
    assert_equal I18n.t("notifiers.invitation_accepted.message", email: "new@example.com", account: account.name), notification.message
  end

  test "validation and membership errors come from the locale file" do
    personal = accounts(:one_personal)
    assert_not personal.destroy
    assert_includes personal.errors.full_messages, I18n.t("activerecord.errors.models.account.attributes.base.personal_not_deletable")

    error = assert_raises(Account::MembershipError) { personal.transfer_ownership_to!(users(:two)) }
    assert_equal I18n.t("account_membership_errors.personal_not_transferable"), error.message
  end

  test "every translation key used in the app exists" do
    missing = self.class.files(KEY_SOURCE_GLOBS).flat_map do |path|
      source = File.read(path)
      keys = source.scan(/(?<![\w.])(?:I18n\.)?t\(\s*"(\.?[a-z0-9_.]+)"/).flatten
      keys += source.scan(/"((?:flashes|account_membership_errors)\.[a-z0-9_.]+)"/).flatten

      keys.uniq.filter_map do |key|
        full = key.start_with?(".") ? "#{self.class.lazy_scope(path)}#{key}" : key
        "#{self.class.relative(path)}: #{full}" unless I18n.exists?(full, :en)
      end
    end

    assert_empty missing, "Add these keys to config/locales/"
  end

  test "views have no hard-coded English" do
    offenders = self.class.files(VIEW_GLOBS).flat_map do |path|
      source = File.read(path).gsub(/<%#.*?%>/m, "")
      erb_code = source.scan(/<%=?(.*?)-?%>/m).flatten
      markup = source.gsub(/<%.*?%>/m, " ")

      found = []
      # Text between tags (ignoring entities like &middot;). Code samples in
      # <code>/<pre> and the bodies of <style>/<script> are not prose.
      text = markup.gsub(%r{<(code|pre|style|script)\b[^>]*>.*?</\1>}m, " ")
        .gsub(/<!--.*?-->/m, " ").gsub(/<[^>]*>/m, " ").gsub(/&[a-z]+;/i, " ")
      found.concat(text.scan(/[A-Za-z][A-Za-z' ]*/).map(&:strip).reject(&:empty?))
      # Text in user-facing attributes.
      found.concat(markup.scan(/\b(?:aria-label|placeholder|title|alt)="([^"]*[A-Za-z][^"]*)"/).flatten)
      # Capitalised words in string literals inside ERB (CSS classes and
      # HTML attribute values are lower case).
      erb_code.each do |code|
        literals = code.scan(/"((?:[^"\\]|\\.)*)"/).flatten
        found.concat(literals.grep(/\b[A-Z][a-z]+/))
      end

      found.map { |string| "#{self.class.relative(path)}: #{string}" }
    end

    assert_empty offenders, "Move these strings into config/locales/"
  end

  test "controllers set no hard-coded flash messages or errors" do
    offenders = self.class.files(CONTROLLER_GLOBS, excludes: CONTROLLER_EXCLUDES).flat_map do |path|
      File.readlines(path).each_with_index.filter_map do |line, index|
        next unless line.match?(/\b(?:alert|notice|error):\s*"|flash(?:\.now)?\[:\w+\]\s*=\s*"/)

        "#{self.class.relative(path)}:#{index + 1}: #{line.strip}"
      end
    end

    assert_empty offenders, "Use t(\"flashes...\") instead"
  end

  test "helpers, mailers and notifiers build no English sentences in Ruby" do
    offenders = self.class.files(RUBY_TEXT_GLOBS, excludes: RUBY_TEXT_EXCLUDES).flat_map do |path|
      File.readlines(path).each_with_index.filter_map do |line, index|
        code = line.sub(/\A\s*#.*/, "")
        next unless code.match?(/"[A-Z][a-z]+(?: [A-Za-z']+)+/)

        "#{self.class.relative(path)}:#{index + 1}: #{line.strip}"
      end
    end

    assert_empty offenders, "Use I18n.t instead"
  end
end
