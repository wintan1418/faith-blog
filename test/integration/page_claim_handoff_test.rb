# frozen_string_literal: true

require "test_helper"

# Regression (9 Dec 2026, a real leader): he opened his claim link, browsed
# Resources, signed in from there and signed up. Sign-up and email
# verification then sent him back to Resources, and the claim was lost. A
# waiting claim now wins over any stored return path, survives browsing, and
# shows as a banner on the feed until it's claimed.
class PageClaimHandoffTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @boss = create_member("handoff_boss", role: :super_admin)
    prep = PagePreparation.new(prepared_by: @boss, leader_name: "Harry Bryans",
                               page_attrs: { name: "Growing Faith Together", handle: "growingfaithhand", category: "ministry" },
                               drafts: [ { text: "A first post." } ])
    assert prep.save
    @claim = prep.claim
  end

  def claim_path = page_claim_path(token: @claim.token)

  test "sign-up from another page with a claim waiting goes to the claim, through email verification" do
    get claim_path
    get resources_root_path
    get new_user_session_path(return_to: resources_root_path)
    post user_registration_path, params: { user: { username: "handoffharry", email: "handoff@example.org", password: "a-strong-pass-123" } }.merge(human_signup_fields)
    assert_redirected_to email_verification_path(return_to: claim_path)

    harry = User.find_by!(username: "handoffharry")
    SecurityCode.where(user: harry).delete_all # sign-up already emailed a code; issue one we know
    issued = SecurityCode.issue!(user: harry, purpose: :verify_email)
    patch email_verification_path, params: { code: issued.code, return_to: resources_root_path }
    assert_redirected_to claim_path
  end

  test "sign-in with a stale return path still lands on the claim" do
    member = create_member("handoff_member", password: "a-strong-pass-123")
    get claim_path
    get resources_root_path
    post user_session_path, params: { user: { email: member.email, password: "a-strong-pass-123" } }
    assert_redirected_to claim_path
  end

  test "a signed-in member with a claim waiting is sent back once, then sees the feed banner" do
    get claim_path
    member = create_member("handoff_signed", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    sign_in member

    get resources_root_path
    assert_redirected_to claim_path
    follow_redirect!
    assert_select "[data-testid=page-claim-button]"

    get feed_path
    assert_response :success
    assert_select "[data-testid=page-claim-banner-link][href=?]", claim_path
    assert_select "[data-testid=page-claim-banner]", text: /Growing Faith Together/

    post claim_path
    get feed_path
    assert_select "[data-testid=page-claim-banner]", false
  end

  test "the banner goes away when the link stops working" do
    get claim_path
    member = create_member("handoff_revoked", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    sign_in member
    @claim.revoke!
    get feed_path
    assert_select "[data-testid=page-claim-banner]", false
  end

  test "the service worker never serves claim, invite or start links from cache" do
    get "/service-worker.js"
    assert_response :success
    assert_includes response.body, "NEVER_CACHE"
    assert_match %r{\\/claim\\/}, response.body
  end
end
