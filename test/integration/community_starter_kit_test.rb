# frozen_string_literal: true

require "test_helper"

# The Community Starter Kit: a pinned welcome post, the owner's first-week
# checklist, ready-to-send invite messages and a printable QR poster.
class CommunityStarterKitTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_member("kit_owner")
    @friend = create_member("kit_friend")
    @stranger = create_member("kit_stranger")
    sign_in @owner
    post communities_path, params: { community: { name: "Northvale Design Team", kind: "workplace" } }
    @community = Community.find_by!(name: "Northvale Design Team")
    @community.community_memberships.create!(user: @friend)
  end

  test "a new community starts with a pinned welcome post from the owner" do
    welcome = @community.breaths.find_by!(welcome: true)
    assert_equal @owner, welcome.user
    assert welcome.pinned?
    assert_match(/Welcome to Northvale Design Team! 👋/, welcome.body)
    assert_match(/what you're working on this week/, welcome.body) # workplace wording

    @community.breaths.create!(user: @friend, body: "Morning all")
    get community_path(@community)
    assert_select "#cw-post-#{welcome.id}.is-pinned .cm-pin-badge", text: /Pinned/
    assert_select "[data-testid=pinned-strip] a[href=?]", "#cw-post-#{welcome.id}"
  end

  test "the welcome post doesn't notify anyone, and other kinds get the general wording" do
    assert_no_difference -> { Notification.where(notification_type: :community_breath).count } do
      post communities_path, params: { community: { name: "The Okafors", kind: "family" } }
    end
    assert_match(/one thing you're looking forward to/, Community.find_by!(name: "The Okafors").breaths.first.body)
  end

  test "the first-week checklist ticks itself off from what happened" do
    get community_path(@community, tab: "about")
    assert_select "[data-testid=community-checklist]", text: /0 of 4 done/
    assert_select "#cm-describe"

    patch describe_community_path(@community), params: { community: { description: "Our team's updates, plans and wins" } }
    @community.breaths.create!(user: @owner, body: "Sprint review moved to Thursday")
    @community.breaths.create!(user: @friend, body: "Thanks!")
    get community_path(@community, tab: "about")
    assert_select "[data-testid=community-checklist]", text: /3 of 4 done/
    assert_select ".cm-kit-step.is-done[data-step=describe]"
    assert_select ".cm-kit-step.is-done[data-step=post]"
    assert_select ".cm-kit-step.is-done[data-step=conversation]"
    assert_select ".cm-kit-step:not(.is-done)[data-step=invite]"
    assert_select "#cm-describe", count: 0

    4.times { |i| @community.community_memberships.create!(user: create_member("kit_extra_#{i}")) }
    get community_path(@community, tab: "about")
    assert_select "[data-testid=community-checklist]", count: 0, message: "all done: the card goes away"
  end

  test "the checklist is the owner's alone, and closing it keeps it closed" do
    sign_in @friend
    get community_path(@community, tab: "about")
    assert_select "[data-testid=community-checklist]", count: 0

    sign_in @owner
    post dismissals_path, params: { key: @community.starter_kit.checklist_key }
    get community_path(@community, tab: "about")
    assert_select "[data-testid=community-checklist]", count: 0
  end

  test "only the owner sets the description" do
    sign_in @friend
    patch describe_community_path(@community), params: { community: { description: "Hijacked" } }
    assert_nil @community.reload.description
  end

  test "the invite kit has three ready messages with the real invite link" do
    url = community_invite_url(code: @community.invite_code)
    get community_path(@community, tab: "about")
    assert_select "[data-testid=community-invite-kit] .cm-template-text", count: 3
    assert_select "[data-testid=community-invite-kit] .cm-template-text" do |areas|
      areas.each { |a| assert_includes a.text, url }
    end
    assert_select "[data-testid=community-invite-kit] a.cm-btn-whatsapp[href*=?]", ERB::Util.url_encode(url)
    assert_select "[data-testid=community-invite-kit] a[href=?]", poster_community_path(@community)
    kit_text = css_select("[data-testid=community-invite-kit]").text
    assert_no_match(/pray|blessed|fellowship|brethren/i, kit_text, "the kit's wording stays neutral")
  end

  test "the poster is members-only and carries the invite link and a QR code" do
    get poster_community_path(@community)
    assert_response :success
    assert_select "[data-testid=community-poster] h1", text: "Join Northvale Design Team"
    assert_select "[data-testid=community-poster] .qr svg"
    assert_includes response.body, community_invite_url(code: @community.invite_code).sub(%r{\Ahttps?://}, "")

    sign_in @stranger
    get poster_community_path(@community)
    assert_redirected_to communities_path
  end

  test "only the owner pins and unpins" do
    breath = @community.breaths.create!(user: @friend, body: "Big news")
    sign_in @friend
    post pin_community_breath_path(@community, breath)
    assert_not breath.reload.pinned?

    sign_in @owner
    post pin_community_breath_path(@community, breath)
    assert breath.reload.pinned?
    delete pin_community_breath_path(@community, breath)
    assert_not breath.reload.pinned?
  end
end
