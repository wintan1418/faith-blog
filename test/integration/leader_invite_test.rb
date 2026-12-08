# frozen_string_literal: true

require "test_helper"

# Invite friends → "Invite a leader or organisation": every member gets one
# reusable start link. A leader who follows it sees a short page about
# Communities, signs up, and any community they start is credited to the
# member's link.
class LeaderInviteTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_member("leader_inviter")
    @leader = create_member("pastor_leader")
  end

  test "the invite page offers both kinds of invite, friend first" do
    sign_in @member
    get invite_friends_path
    assert_response :success
    assert_select "[data-testid=invite-tab-friend][aria-current=page]"
    assert_select "[data-testid=invite-tab-leader][href=?]", invite_friends_path(for: "leader")
    assert_select "[data-testid=leader-panel]", count: 0
    assert_equal 0, OutreachInvite.by_member.count, "no link is made until the leader tab is opened"
  end

  test "the leader tab shows the member's own link, share buttons and the neutral one-pager" do
    sign_in @member
    get invite_friends_path(for: "leader")
    assert_response :success
    link = OutreachInvite.by_member.find_by!(sent_by: @member)
    assert_select "[data-testid=invite-tab-leader][aria-current=page]"
    assert_select "[data-testid=leader-panel][data-controller=invite-share][data-invite-share-url-value=?]", outreach_start_url(token: link.token, host: "www.example.com")
    assert_select "[data-testid=leader-panel][data-invite-share-image-value=?]", "/outreach/start-your-community.jpg"
    %w[copyLink share shareImage copyMessage].each do |action|
      assert_select "[data-action=?]", "invite-share##{action}"
    end
    assert_select "a[href^='https://api.whatsapp.com/send?text=']"

    get invite_friends_path(for: "leader")
    assert_equal 1, OutreachInvite.by_member.where(sent_by: @member).count, "the link is reused, not duplicated"
  end

  test "the message is neutral and carries the link" do
    link = OutreachInvite.member_link_for(@member)
    text = link.share_text(host: "brethreign.com")
    assert_includes text, "brethreign.com/start/#{link.token}"
    assert_match(/team, club, church or organisation/, text)
    assert_match(/support list/, text)
    refute_match(/pray|founder|Juwon|congregation|ministry/i, text)
  end

  test "member links never show in the admin outreach list" do
    OutreachInvite.member_link_for(@member)
    assert_empty OutreachInvite.listed.by_member
  end

  test "a guest following the link sees the landing page, and the member is remembered as inviter" do
    link = OutreachInvite.member_link_for(@member)
    get outreach_start_path(token: link.token)
    assert_response :success
    assert_select "[data-testid=leader-landing]"
    assert_select "a[data-testid=leader-start][href=?]", new_user_registration_path
    assert_match @member.display_name, response.body
    assert cookies[InviteAttribution::COOKIE.to_s].present?
    assert link.reload.clicked_at.present?
  end

  test "a signed-in leader goes straight to communities, and the community is credited to the member" do
    link = OutreachInvite.member_link_for(@member)
    sign_in @leader
    get outreach_start_path(token: link.token)
    assert_redirected_to communities_path
    post communities_path, params: { community: { name: "Northvale Design Team", kind: "workplace" } }
    community = Community.find_by!(name: "Northvale Design Team")
    assert_equal community.id, link.reload.community_id
    assert_equal 1, link.communities_count

    sign_in @member
    get invite_friends_path(for: "leader")
    assert_select "[data-testid=leader-count]", text: /Your invite led to 1 community/
  end

  test "communities points members to the leader invite" do
    sign_in @member
    get communities_path
    assert_select "a[data-testid=communities-invite-leader][href=?]", invite_friends_path(for: "leader")
  end
end
