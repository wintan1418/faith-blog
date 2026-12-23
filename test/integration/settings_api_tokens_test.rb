# frozen_string_literal: true

require "test_helper"

class SettingsApiTokensTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_member("tokens_ui", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                         created_at: 30.days.ago)
    @page = Page.create!(name: "River Hall", handle: "riverhall", category: "church", created_by: @member)
    @page.memberships.create!(user: @member, role: :owner, status: :active)
  end

  test "signed-out visitors are sent to sign in" do
    get settings_api_tokens_path
    assert_redirected_to new_user_session_path
  end

  test "the page explains the API, links the docs and offers the member's pages" do
    sign_in @member
    get settings_api_tokens_path

    assert_response :success
    assert_select "h1", "API"
    assert_select ".settings-tab.is-active", "API"
    assert_select "a[href=?]", developers_path
    assert_select "select[name='api_token[page_id]'] option", text: "River Hall (@riverhall)"
    assert_select "p", text: /No tokens yet/
  end

  test "making a token shows it once, then only its last 4 characters" do
    sign_in @member
    assert_difference -> { @member.api_tokens.count }, 1 do
      post settings_api_tokens_path, params: { api_token: { name: "GoHighLevel", page_id: @page.id } }
    end

    assert_response :created
    token = @member.api_tokens.last
    assert_equal @page, token.page
    shown = css_select("[data-testid='new-api-token'] code").text.strip
    assert shown.start_with?("brk_")
    assert_equal token.token_digest, ApiToken.digest(shown)

    get settings_api_tokens_path
    assert_select "[data-testid='new-api-token']", 0
    assert_not_includes response.body, shown
    assert_select "[data-testid='api-token-list'] li", 1
    assert_select ".api-hint", "brk_...#{shown.last(4)}"
    assert_select ".sec-device-meta", /Posts as @riverhall/
  end

  test "a page the member doesn't run is ignored, and a blank name is refused" do
    other = Page.create!(name: "Elsewhere", handle: "elsewhere", category: "church", created_by: create_member("elsewhere_owner"))
    sign_in @member

    post settings_api_tokens_path, params: { api_token: { name: "Mine", page_id: other.id } }
    assert_response :created
    assert_nil @member.api_tokens.last.page

    assert_no_difference -> { ApiToken.count } do
      post settings_api_tokens_path, params: { api_token: { name: "" } }
    end
    assert_response :unprocessable_entity
    assert_select ".api-error", /Name can't be blank/
  end

  test "a token can be made read only, and the list says so" do
    sign_in @member
    get settings_api_tokens_path
    assert_select "select#api_token_access option[value=manage][selected]"

    post settings_api_tokens_path, params: { api_token: { name: "Dashboard", access: "read" } }
    token = @member.api_tokens.find_by!(name: "Dashboard")
    assert_equal "posts:read", token.scopes
    assert token.read_only?
    assert_match(/Reads as you/, response.body)

    post settings_api_tokens_path, params: { api_token: { name: "Zapier", access: "everything" } }
    assert_equal "posts:write posts:read", @member.api_tokens.find_by!(name: "Zapier").scopes
  end

  test "revoking a token stops it working and removes it from the list" do
    token = ApiToken.issue!(user: @member, name: "Zapier")
    sign_in @member

    delete settings_api_token_path(token)
    assert_redirected_to settings_api_tokens_path
    assert token.reload.revoked?
    assert_nil ApiToken.authenticate(token.plain_token)

    follow_redirect!
    assert_select "[data-testid='api-token-list']", 0
  end

  test "can't revoke someone else's token" do
    theirs = ApiToken.issue!(user: create_member("other_tokens"), name: "Theirs")
    sign_in @member

    delete settings_api_token_path(theirs)
    assert_response :not_found
    assert_not theirs.reload.revoked?
  end

  test "the developer docs are public and walk through GoHighLevel" do
    get developers_path

    assert_response :success
    assert_select "h1", /Post to Brethreign/
    assert_select ".dev-recipe li", minimum: 6
    assert_includes response.body, "/api/v1/posts"
    assert_includes response.body, "Custom Webhook"
    assert_not_includes css_select(".dev-page").text, "—" # no em dashes in the copy
  end
end
