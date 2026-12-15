# frozen_string_literal: true

require "test_helper"

# Communities (grown from Prayer Circles): private groups with a members-only
# stream and prayer list, joined by invite link only.
class CommunitiesTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_member("community_owner")
    @friend = create_member("community_friend")
    @stranger = create_member("community_stranger")
  end

  def create_community(kind: "church")
    sign_in @owner
    post communities_path, params: { community: { name: "Grace Youth", description: "Us", kind: kind } }
    Community.find_by!(name: "Grace Youth")
  end

  test "creating a community makes the creator its owner-member, with the kind picked" do
    community = create_community(kind: "workplace")
    assert community.member?(@owner)
    assert community.owned_by?(@owner)
    assert_equal 1, community.members_count
    assert community.kind_workplace?
    assert community.invite_code.present?

    get community_path(community, tab: "about")
    assert_select ".cm-head .cm-badge", text: "Workplace"
    assert_select "input.cm-invite-link[value=?]", community_invite_url(code: community.invite_code)
    assert_select "a.cm-btn-whatsapp[href^='https://api.whatsapp.com/send?text=']"
  end

  test "non-members are turned away from a private community" do
    community = create_community
    sign_in @stranger
    get community_path(community)
    assert_redirected_to communities_path
    follow_redirect!
    assert_match(/private/i, response.body)
  end

  test "a signed-in non-member confirms, then joins; the owner is told; garbage codes bounce" do
    community = create_community
    sign_in @friend

    get community_invite_path(code: community.invite_code)
    assert_response :success
    assert_select "form[action='#{community_invite_path(code: community.invite_code)}'][method='post']"
    assert_not community.reload.member?(@friend)

    assert_difference -> { @owner.notifications.community_joined.count }, 1 do
      post community_invite_path(code: community.invite_code)
    end
    assert_redirected_to community_path(community)
    assert community.reload.member?(@friend)
    assert_equal 2, community.members_count
    follow_redirect!
    assert_select "[data-testid=community-welcome]", text: /Welcome to Grace Youth/

    get community_invite_path(code: "notarealcode")
    assert_redirected_to communities_path
  end

  test "a guest sees the invite landing, signs up, verifies and lands inside, already a member" do
    community = create_community
    community.community_memberships.create!(user: @friend)
    sign_out @owner

    get community_invite_path(code: community.invite_code)
    assert_response :success
    assert_select "h1.cm-invite-title", text: "Grace Youth"
    assert_select "a[href=?]", new_user_registration_path, text: /Join Brethreign free/
    assert_select "a[href=?]", new_user_session_path

    newcomer = create_member("community_newcomer") # stands in for the sign-up form
    sign_in newcomer
    get email_verification_path(return_to: community_invite_path(code: community.invite_code)) # the web sign-up lands here
    newcomer.update_column(:email_verified_at, Time.current)
    get community_invite_path(code: community.invite_code) # where verifying sends them back
    assert_redirected_to community_path(community)
    assert community.reload.member?(newcomer)
    follow_redirect!
    assert_select "[data-testid=community-welcome]"
    assert_equal 1, @owner.notifications.community_joined.where(actor: newcomer).count
  end

  test "in the app the invite is finished on the first page they open after signing up" do
    community = create_community
    sign_out @owner

    get community_invite_path(code: community.invite_code)
    newcomer = create_member("community_appuser", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    sign_in newcomer
    get feed_path
    assert_redirected_to community_path(community)
    assert community.reload.member?(newcomer)
  end

  test "posts in the community notify the other members only" do
    community = create_community
    community.community_memberships.create!(user: @friend)

    sign_in @owner
    assert_difference -> { @friend.notifications.community_breath.count }, 1 do
      assert_no_difference -> { @owner.notifications.count } do
        post community_breaths_path(community), params: { community_breath: { body: "Grace tonight, brethren." } }
      end
    end
    get community_path(community)
    assert_match "Grace tonight, brethren.", response.body
  end

  test "prayer list: add, amen toggle, mark answered with notification" do
    community = create_community
    community.community_memberships.create!(user: @friend)

    sign_in @owner
    assert_difference -> { @friend.notifications.community_prayer.count }, 1 do
      post community_prayers_path(community), params: { community_prayer: { title: "Job interview Friday" } }
    end
    prayer = community.prayers.find_by!(title: "Job interview Friday")

    sign_in @friend
    post amen_community_prayer_path(community, prayer)
    assert_equal 1, prayer.reload.amens_count
    post amen_community_prayer_path(community, prayer)
    assert_equal 0, prayer.reload.amens_count, "amen must toggle off"

    post answered_community_prayer_path(community, prayer)
    assert prayer.reload.prayer_open?, "only the asker or the owner can mark it answered"

    sign_in @owner
    assert_difference -> { @friend.notifications.community_prayer_answered.count }, 1 do
      post answered_community_prayer_path(community, prayer)
    end
    assert prayer.reload.prayer_answered?
    get community_path(community, tab: "prayers")
    assert_select ".cm-answered", text: /Job interview Friday/
  end

  test "the owner sees members and can remove one, but not themselves" do
    community = create_community
    community.community_memberships.create!(user: @friend)

    get community_path(community, tab: "members")
    assert_select ".cm-member", count: 2
    assert_select ".cm-member .cm-badge", text: "Owner"

    delete remove_member_community_path(community, user_id: @friend.id)
    assert_not community.reload.member?(@friend)
    delete remove_member_community_path(community, user_id: @owner.id)
    assert community.reload.member?(@owner)

    sign_in @friend
    delete remove_member_community_path(community, user_id: @owner.id)
    assert community.reload.member?(@owner), "only the owner removes members"
  end

  test "members can leave but owners must delete" do
    community = create_community
    community.community_memberships.create!(user: @friend)

    sign_in @friend
    delete leave_community_path(community)
    assert_not community.reload.member?(@friend)

    sign_in @owner
    delete leave_community_path(community)
    assert community.reload.member?(@owner)

    delete community_path(community)
    assert_nil Community.find_by(id: community.id)
  end

  test "rotating the invite kills the old link" do
    community = create_community
    old_code = community.invite_code

    post rotate_invite_community_path(community)
    assert_not_equal old_code, community.reload.invite_code

    sign_in @friend
    post community_invite_path(code: old_code)
    assert_redirected_to communities_path
    assert_not community.reload.member?(@friend)
  end

  test "old Prayer Circle links redirect to Communities" do
    community = create_community
    get "/circles"
    assert_redirected_to "/communities"
    assert_equal 301, response.status
    get "/circles/#{community.slug}"
    assert_redirected_to "/communities/#{community.slug}"
    get "/circles/join/#{community.invite_code}"
    assert_redirected_to "/c/#{community.invite_code}"
  end

  test "the feed's left rail and the menu lead to Communities" do
    community = create_community
    get feed_path
    assert_select "a[href=?]", communities_path, minimum: 1
    assert_select "a.eg-rail-community[href=?]", community_path(community)
  end
end
