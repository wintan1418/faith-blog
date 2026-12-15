# frozen_string_literal: true

require "test_helper"

# A community as a team space: channels, the weekly check-in, the asks board.
class CommunityWorkspaceTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @owner = create_member("table_host")
    @member = create_member("table_member")
    @stranger = create_member("table_stranger")
    sign_in @owner
    post communities_path, params: { community: { name: "Founders Table", kind: "founders" } }
    @community = Community.find_by!(name: "Founders Table")
    @community.community_memberships.create!(user: @member)
  end

  test "a founders community starts with channels, and posts go into the one you are in" do
    assert_equal %w[Introductions Wins Asks Prayer], @community.channels.ordered.pluck(:name)

    post community_breaths_path(@community), params: { community_breath: { body: "We closed our first customer", channel: "wins" } }
    assert_redirected_to community_path(@community, channel: "wins")
    post community_breaths_path(@community), params: { community_breath: { body: "Hello everyone" } }

    get community_path(@community, channel: "wins")
    assert_select ".csl-link.is-on .csl-label", "wins"
    assert_select "[data-testid=channel-title]", /wins/
    assert_match "We closed our first customer", response.body
    assert_no_match "Hello everyone", response.body

    # General is a channel of its own: it does not repeat the others.
    get community_path(@community)
    assert_select ".csl-link.is-on .csl-label", "general"
    assert_match "Hello everyone", response.body
    assert_no_match "We closed our first customer", response.body
  end

  test "only the owner adds and removes channels, and removed channels keep their posts" do
    post community_channels_path(@community), params: { community_channel: { name: "Hiring" } }
    assert @community.channels.exists?(slug: "hiring")
    post community_breaths_path(@community), params: { community_breath: { body: "Looking for a designer", channel: "hiring" } }

    sign_out @owner
    sign_in @member
    post community_channels_path(@community), params: { community_channel: { name: "Sneaky" } }
    assert_not @community.channels.exists?(slug: "sneaky")
    delete community_channel_path(@community, "hiring")
    assert @community.channels.exists?(slug: "hiring")

    sign_out @member
    sign_in @owner
    delete community_channel_path(@community, "hiring")
    assert_not @community.channels.exists?(slug: "hiring")
    assert_nil CommunityBreath.find_by!(body: "Looking for a designer").channel_id
  end

  test "the weekly check-in: one goal a week, reported by its owner only" do
    post community_checkins_path(@community), params: { community_checkin: { goal: "Call five customers" } }
    post community_checkins_path(@community), params: { community_checkin: { goal: "Call ten customers" } }
    checkin = @community.checkins.sole
    assert_equal "Call ten customers", checkin.goal
    assert_equal CommunityCheckin.this_week, checkin.week_on

    get community_path(@community, tab: "week")
    assert_select ".cw-goal", "Call ten customers"

    sign_out @owner
    sign_in @member
    patch community_checkin_path(@community, checkin), params: { community_checkin: { status: "done" } }
    assert_response :not_found
    assert checkin.reload.is_open?
    sign_in @member # the 404 above ends without saving the session
    get community_path(@community, tab: "week")
    assert_match "Call ten customers", response.body
    assert_match "What is the one thing you will do this week?", response.body

    sign_out @member
    sign_in @owner
    patch community_checkin_path(@community, checkin), params: { community_checkin: { status: "done", outcome: "Six said yes" } }
    assert checkin.reload.is_done?
    assert_equal "Six said yes", checkin.outcome
  end

  test "a streak counts weeks in a row that were kept" do
    week = CommunityCheckin.this_week
    [ 7, 14 ].each { |d| @community.checkins.create!(user: @owner, week_on: week - d, goal: "x", status: :done) }
    @community.checkins.create!(user: @owner, week_on: week - 28, goal: "x", status: :done)
    assert_equal 2, CommunityCheckin.streak_for(@community, @owner)
  end

  test "asks and offers: posted to the board and the stream, closed by the author" do
    assert_difference -> { @community.breaths.count }, 1 do
      post community_asks_path(@community), params: { community_ask: { kind: "ask", title: "An introduction to a payments lawyer", details: "Nigeria or UK" } }
    end
    ask = @community.asks.sole
    assert_equal "asks", @community.breaths.order(:id).last.channel.slug
    assert_match "Ask: An introduction to a payments lawyer", @community.breaths.order(:id).last.body

    sign_out @owner
    sign_in @member
    get community_path(@community, tab: "asks")
    assert_select ".cw-goal", "An introduction to a payments lawyer"
    assert_select "a[data-testid=ask-respond][href=?]", user_path("table_host")
    post close_community_ask_path(@community, ask)
    assert_not ask.reload.closed?
    post community_asks_path(@community), params: { community_ask: { kind: "offer", title: "I can review your pitch deck" } }
    assert @community.asks.is_offer.exists?

    sign_out @member
    sign_in @owner
    post close_community_ask_path(@community, ask)
    assert ask.reload.closed?
    get community_path(@community, tab: "asks")
    assert_select ".cw-sorted li", /payments lawyer/
  end

  test "posts keep simple formatting and nothing a member types can run as markup" do
    post community_breaths_path(@community), params: { community_breath: { body: "**Big news** and *thanks*\n\n- one\n- two\n\nSee https://example.com/deck. <script>alert(1)</script>" } }
    get community_path(@community)
    assert_select ".cw-text strong", "Big news"
    assert_select ".cw-text em", "thanks"
    assert_select ".cw-text ul.cw-ul li", 2
    assert_select ".cw-text a[href='https://example.com/deck'][rel~=nofollow]"
    assert_no_match "<script>alert(1)</script>", response.body
    assert_select "#cm-compose textarea[placeholder=?]", "Message #general"
  end

  test "the owner invites a whole group by email, once each, and nobody else can" do
    include_jobs = ActionMailer::Base.deliveries.size
    assert_enqueued_emails 2 do
      post community_invites_path(@community), params: { community_invite: { emails: "ada@example.com, Tunde@Example.com\nnot-an-email #{@member.email}", note: "We are moving here" } }
    end
    assert_equal %w[ada@example.com tunde@example.com], @community.email_invites.order(:email).pluck(:email)
    assert_match "2 invites sent", flash[:notice]
    assert_match "1 not a valid address", flash[:notice]
    assert_match "1 already invited or already a member", flash[:notice]
    assert_equal include_jobs, ActionMailer::Base.deliveries.size

    assert_enqueued_emails 0 do
      post community_invites_path(@community), params: { community_invite: { emails: "ada@example.com" } }
    end

    mail = CommunityInviteMailer.with(invite: @community.email_invites.first, note: "We are moving here").invite
    assert_equal [ "ada@example.com" ], mail.to
    assert_match "Founders Table", mail.subject
    assert_match "/c/#{@community.invite_code}", mail.html_part.body.to_s
    assert_match "We are moving here", mail.text_part.body.to_s

    sign_out @owner
    sign_in @member
    post community_invites_path(@community), params: { community_invite: { emails: "sneaky@example.com" } }
    assert_redirected_to community_path(@community)
    assert_not @community.email_invites.exists?(email: "sneaky@example.com")
    get community_path(@community)
    assert_select "[data-testid=email-invites]", 0
  end

  test "the public invite page says what is inside" do
    sign_out @owner
    get community_invite_path(code: @community.invite_code)
    assert_match "Channels for Introductions, Wins, Asks, and Prayer", response.body
    assert_match "A weekly check-in", response.body
  end

  test "outsiders see nothing, and a family group has no workspace tabs" do
    sign_out @owner
    sign_in @stranger
    get community_path(@community, tab: "week")
    assert_redirected_to communities_path
    post community_asks_path(@community), params: { community_ask: { title: "Let me in" } }
    assert_equal 0, @community.asks.count
    post community_checkins_path(@community), params: { community_checkin: { goal: "Sneak" } }
    assert_equal 0, @community.checkins.count

    sign_out @stranger
    sign_in @owner
    post communities_path, params: { community: { name: "The Family", kind: "family" } }
    family = Community.find_by!(name: "The Family")
    get community_path(family)
    assert_select "[data-testid=tab-week]", 0
    get community_path(family, tab: "asks")
    assert_select ".cw-asks", 0
    post community_checkins_path(family), params: { community_checkin: { goal: "Dinner" } }
    assert_equal 0, family.checkins.count
  end
end
