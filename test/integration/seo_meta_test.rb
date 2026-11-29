require "test_helper"

# Page meta, OpenGraph, robots rules and the sitemap. Public pages are
# indexable and describe themselves; everything behind sign-in, /settings
# and /staff is noindex, and no meta tag ever carries user or account data.
class SeoMetaTest < ActionDispatch::IntegrationTest
  PUBLIC_PAGES = {
    "home" => -> { root_path },
    "sign in" => -> { new_session_path },
    "sign up" => -> { new_registration_path },
    "password reset" => -> { new_password_path },
    "API docs" => -> { api_docs_path }
  }.freeze

  PUBLIC_PAGES.each do |name, path|
    test "#{name} has description, canonical and OpenGraph tags and is indexable" do
      page_path = instance_exec(&path)
      get page_path, params: { utm_source: "newsletter" }
      assert_response :success

      url = "http://www.example.com#{page_path}"
      assert_select "link[rel=canonical][href=?]", url
      assert_select "meta[property='og:url'][content=?]", url
      assert_select "meta[property='og:type'][content=?]", "website"
      assert_select "meta[property='og:site_name'][content=?]", "JumpStart Pro Plus"
      assert_select "meta[property='og:image'][content=?]", "http://www.example.com/icon.png"
      assert_select "meta[name='twitter:card'][content=?]", "summary"
      assert_select "meta[name=robots]", false

      description = meta_content("name", "description")
      assert description.present?
      assert_equal description, meta_content("property", "og:description")
      assert_includes css_select("title").first.text, meta_content("property", "og:title")
    end
  end

  test "public pages describe themselves rather than all using the default" do
    descriptions = PUBLIC_PAGES.values.map do |path|
      get instance_exec(&path)
      meta_content("name", "description")
    end
    assert_equal descriptions.size, descriptions.uniq.size
  end

  test "canonical base URL is https://APP_HOST in production, the request's elsewhere" do
    request = Struct.new(:base_url).new("http://proxy.internal:3000")
    with_env("APP_HOST", "app.example.org") do
      assert_equal "https://app.example.org", Sitemap.base_url(request, production: true)
      assert_equal "http://proxy.internal:3000", Sitemap.base_url(request, production: false)
    end
    with_env("APP_HOST", nil) do
      assert_equal "http://proxy.internal:3000", Sitemap.base_url(request, production: true)
    end
  end

  test "signed-in pages are noindex" do
    sign_in_as users(:one)
    [ current_account_path, accounts_path, notifications_path, whats_new_path, account_members_path ].each do |path|
      get path
      assert_response :success, path
      assert_noindex path
    end
  end

  test "settings pages are noindex" do
    sign_in_as users(:one)
    [ settings_sessions_path, settings_notifications_path, settings_connected_accounts_path ].each do |path|
      get path
      assert_response :success, path
      assert_noindex path
    end
  end

  test "staff pages are noindex" do
    staff = User.create!(email_address: "staff@example.com", password: valid_password)
    staff.update!(staff: true)
    sign_in_as staff
    [ staff_dashboard_path, staff_users_path, staff_user_path(users(:two)), staff_audit_events_path ].each do |path|
      get path
      assert_response :success, path
      assert_noindex path
    end
  end

  test "public pages rendered for a signed-in user stay indexable but carry no user data" do
    sign_in_as users(:one)
    get root_path
    assert_select "link[rel=canonical]"
    assert_no_user_data_in_meta users(:one)
  end

  test "invitation token links are noindex" do
    get invitation_acceptance_path("not-a-real-token")
    assert_noindex "invitation"
  end

  test "no user or account data appears in any meta tag" do
    staff = User.create!(email_address: "staff@example.com", password: valid_password)
    staff.update!(staff: true)
    sign_in_as staff

    get staff_user_path(users(:two))
    assert_response :success
    assert_no_user_data_in_meta users(:two)

    sign_in_as users(:one)
    get account_path(accounts(:acme))
    assert_response :success
    assert_no_user_data_in_meta users(:one), accounts(:acme).name
  end

  test "sitemap lists exactly the public pages with absolute URLs" do
    get sitemap_path
    assert_response :success
    assert_equal "application/xml", response.media_type
    assert_includes response.headers["Cache-Control"], "public"

    locs = Nokogiri::XML(response.body).remove_namespaces!.xpath("//url/loc").map(&:text)
    expected = PUBLIC_PAGES.values.map { |path| "http://www.example.com#{instance_exec(&path)}" }
    assert_equal expected.sort, locs.sort

    [ "/staff", "/settings", "/account", "/notifications", "/api/", "/whats_new" ].each do |private_path|
      assert locs.none? { |loc| URI(loc).path.start_with?(private_path) }, "#{private_path} must not be in the sitemap"
    end
  end

  test "sitemap is public and the same when signed in" do
    get sitemap_path
    signed_out = response.body

    sign_in_as users(:one)
    get sitemap_path
    assert_equal signed_out, response.body
    assert_not_includes response.body, users(:one).email_address
  end

  test "robots.txt disallows private areas and points to the sitemap with an absolute URL" do
    assert_not Rails.root.join("public/robots.txt").exist?, "a static robots.txt would shadow the dynamic one"

    get "/robots.txt"
    assert_response :success
    assert_equal "text/plain", response.media_type
    assert_includes response.headers["Cache-Control"], "public"

    robots = response.body
    %w[ /staff /settings /account /accounts /api /notifications ].each do |path|
      assert_match(/^Disallow: #{Regexp.escape(path)}$/, robots)
    end
    assert_match(/^User-agent: \*$/, robots)
    assert_match(/^Allow: \/$/, robots)
    assert_match(/^Sitemap: http:\/\/www\.example\.com\/sitemap\.xml$/, robots)
  end

  test "robots.txt is the same when signed in and sets no session cookie" do
    get "/robots.txt"
    signed_out = response.body
    assert_nil response.headers["Set-Cookie"]

    sign_in_as users(:one)
    get "/robots.txt"
    assert_equal signed_out, response.body
  end

  test "robots.txt sitemap URL uses APP_HOST in production" do
    controller = RobotsController.new
    with_env("APP_HOST", "app.example.org") do
      request = Struct.new(:base_url).new("http://proxy.internal:3000")
      body = controller.send(:body_for, Sitemap.base_url(request, production: true))
      assert_match(/^Sitemap: https:\/\/app\.example\.org\/sitemap\.xml$/, body)
    end
  end

  private
    def meta_content(attribute, value)
      css_select("meta[#{attribute}='#{value}']").first&.[]("content")
    end

    def assert_noindex(label)
      assert_select "meta[name=robots][content=?]", "noindex, nofollow", { count: 1 }, "#{label} should be noindex"
      assert_select "link[rel=canonical]", { count: 0 }, "#{label} should have no canonical URL"
      assert_select "meta[property='og:url']", { count: 0 }, "#{label} should have no og:url"
    end

    def assert_no_user_data_in_meta(user, *other_values)
      values = css_select("head meta").map { |meta| meta["content"].to_s } +
        css_select("head link[rel=canonical]").map { |link| link["href"].to_s }
      forbidden = [ user.email_address, *other_values ]
      forbidden.each do |secret|
        assert values.none? { |value| value.include?(secret) }, "meta tags must not include #{secret.inspect}"
      end
    end

    def with_env(key, value)
      previous = ENV[key]
      ENV[key] = value
      yield
    ensure
      ENV[key] = previous
    end
end
