require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  test "should get home" do
    get root_url
    assert_response :success
  end

  test "signed-out home describes the product, not its design or stack" do
    get root_url
    assert_response :success
    assert_select "main", text: /Sign in to manage your account and your team's workspace\./

    main_text = css_select("main").text
    assert_no_match(/consulting aesthetics/i, main_text)
    assert_no_match(/Hotwire/i, main_text)
    assert_no_match(/Rails/i, main_text)

    assert_select "main a", text: "Sign in"
    assert_select "main a", text: "Sign up"
  end

  test "signed-in home has a single Sign out control, in the top bar" do
    user = users(:one)
    sign_in_as user

    get root_url
    assert_response :success
    assert_select "main", text: /Signed in as\s+#{Regexp.escape(user.email_address)}/

    sign_out_controls = css_select("form[action='#{session_path}'] button, form[action='#{session_path}'] input[type=submit]")
      .select { |control| (control.text.presence || control["value"]).to_s.strip == "Sign out" }
    assert_equal 1, sign_out_controls.size
    assert_select "nav[aria-label=Main]", text: /Sign out/
    assert_select "main form[action='#{session_path}']", count: 0

    main_text = css_select("main").text
    assert_no_match(/consulting aesthetics|Hotwire|Rails/i, main_text)
  end
end
