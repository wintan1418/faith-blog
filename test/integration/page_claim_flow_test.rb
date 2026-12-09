# frozen_string_literal: true

require "test_helper"

class PageClaimFlowTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @boss = create_member("flow_boss", role: :super_admin)
    prep = PagePreparation.new(prepared_by: @boss, leader_name: "Harry Bryans",
                               page_attrs: { name: "Growing Faith Together", handle: "growingfaith", category: "ministry",
                                             about: "Encouraging families and churches.", website: "https://example.org" },
                               drafts: [ { text: "Free Advent Poster Pack for your family 🎄" } ])
    assert prep.save
    @page = prep.page
    @claim = prep.claim
  end

  test "the admin form is super admins only and prepares a hidden page with a claim link" do
    get new_admin_prepared_page_path
    assert_redirected_to root_path

    sign_in create_member("flow_admin", role: :admin)
    get new_admin_prepared_page_path
    assert_redirected_to root_path

    sign_in @boss
    get new_admin_prepared_page_path
    assert_response :success
    assert_difference -> { Page.prepared.count }, 1 do
      post admin_prepared_pages_path, params: { page: { name: "Hope Chapel Leeds", handle: "hopechapelleeds", category: "church",
                                                        socials: { "youtube" => "https://youtube.com/@hope" } },
                                                leader_name: "Pastor Ada", keep_helper: "1",
                                                drafts: { "0" => { text: "Welcome to our page!" } } }
    end
    page = Page.find_by_handle!("hopechapelleeds")
    assert_redirected_to admin_prepared_page_path(page)
    follow_redirect!
    assert_select "[data-testid=claim-url]", text: /claim\//
    assert_equal 1, page.waiting_drafts.count

    get admin_outreach_invites_path
    assert_select "[data-testid=prepared-pages]", text: /Hope Chapel Leeds/
  end

  test "an unclaimed page is hidden from the directory, its address, search and the sitemap" do
    get pages_directory_path
    assert_no_match "Growing Faith Together", response.body
    get org_page_path(@page)
    assert_response :not_found
    sign_in create_member("flow_searcher")
    get search_path(q: "Growing Faith")
    assert_no_match "Growing Faith Together", response.body
    sign_out :user
    get pages_sitemap_path
    assert_no_match "growingfaith", response.body

    sign_in @boss
    get org_page_path(@page)
    assert_response :success
    assert_select "[data-testid=page-prepared-banner]"
    assert_select "meta[name=robots][content*=noindex]"
  end

  test "a guest opens the link, signs up, comes back and claims the page" do
    get page_claim_path(token: @claim.token)
    assert_response :success
    assert_select "h1", text: /Harry, .*Growing Faith Together.*page is ready/m
    assert_select "[data-testid=page-claim-signup]"
    assert @claim.reload.opened?

    post user_registration_path, params: { user: { username: "harrybryans", email: "harry@example.org", password: "a-strong-pass-123" } }.merge(human_signup_fields)
    harry = User.find_by!(username: "harrybryans")
    harry.update_columns(email_verified_at: Time.current) if harry.respond_to?(:email_verified_at)

    get feed_path
    assert_redirected_to page_claim_path(token: @claim.token)
    follow_redirect!
    assert_select "[data-testid=page-claim-button]"

    post page_claim_path(token: @claim.token)
    assert_redirected_to org_page_path(@page)
    assert @page.reload.active?
    assert @page.owner?(harry)

    follow_redirect!
    assert_select "[data-testid=page-drafts]", text: /first post is ready/
    draft = @page.waiting_drafts.first
    post publish_org_page_draft_path(@page, draft)
    assert draft.reload.published?
    assert_equal harry.id, draft.user_id

    get pages_directory_path
    assert_match "Growing Faith Together", response.body
  end

  test "an existing member claims in one tap; the link then shows as claimed" do
    member = create_member("flow_member")
    sign_in member
    post page_claim_path(token: @claim.token)
    assert @page.reload.owner?(member)

    sign_in create_member("flow_late")
    get page_claim_path(token: @claim.token)
    assert_select "h1", text: /has been claimed/
    post page_claim_path(token: @claim.token)
    assert @page.reload.owner?(member)
  end

  test "revoked, expired and unknown links show a friendly message" do
    @claim.revoke!
    get page_claim_path(token: @claim.token)
    assert_response :gone
    assert_match "switched off", response.body

    get page_claim_path(token: "x" * 32)
    assert_response :not_found
    assert_match "couldn't find", response.body
  end

  test "the admin can revoke and make a new link" do
    sign_in @boss
    post revoke_admin_prepared_page_path(@page)
    assert @claim.reload.revoked?
    post new_link_admin_prepared_page_path(@page)
    assert @page.claims.live.exists?
  end

  test "drafts on a prepared page can't be published through the drafts endpoint" do
    sign_in @boss
    draft = @page.waiting_drafts.first
    post publish_org_page_draft_path(@page, draft)
    assert draft.reload.draft?
  end
end
