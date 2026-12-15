# frozen_string_literal: true

require "test_helper"

# What makes a community a full team chat: live updates, unread counts,
# editing, search, saved posts, roles, announcement and private channels,
# alert settings, @everyone, files, polls and events.
class CommunityChatTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActionCable::TestHelper

  PICTURE = Rails.public_path.join("share/remote-work/overview-portrait.png")

  setup do
    @owner, @admin, @mod, @member, @other, @outsider = %w[cc_owner cc_admin cc_mod cc_member cc_other cc_outsider].map do |name|
      create_member(name, welcomed_at: Time.current, tour_completed_at: Time.current)
    end
    @community = Community.create!(name: "Chat Complete", kind: :church, owner: @owner)
    { @owner => :owner, @admin => :admin, @mod => :moderator, @member => :member, @other => :member }.each do |user, role|
      @community.community_memberships.create!(user: user, role: role)
    end
    @general = @community.breaths.create!(user: @owner, body: "Welcome, everyone.")
  end

  def membership(user) = @community.community_memberships.find_by!(user: user)
  def alerts(user, type) = Notification.where(user: user, notification_type: type).count

  # ── Live updates ────────────────────────────────────────────────────

  test "a new post, a reply and a reaction each tell open pages which post changed" do
    stream = Turbo::StreamsChannel.send(:stream_name_from, [ @community, :live ])
    sign_in @member
    assert_broadcasts(stream, 1) { post community_breaths_path(@community), params: { community_breath: { body: "Hello" } } }
    created = @community.breaths.order(:id).last
    assert_broadcasts(stream, 1) { post community_breath_replies_path(@community, created), params: { community_reply: { body: "Hi" } } }
    assert_broadcasts(stream, 1) { post react_community_breath_path(@community, created), params: { emoji: "👍" } }
  end

  test "the page fetches one post drawn for the person asking" do
    sign_in @member
    get community_breath_path(@community, @general)
    assert_response :success
    assert_select "article#cw-post-#{@general.id}"
    assert_not_includes response.body, "<body", "just the post, not a whole page"

    wins = @community.channels.create!(name: "Wins")
    get community_breath_path(@community, @general, channel: wins.slug)
    assert_response :no_content, "a post from elsewhere is not added to the channel being read"
  end

  # ── Unread ──────────────────────────────────────────────────────────

  test "unread counts per channel, cleared by reading" do
    wins = @community.channels.create!(name: "Wins")
    sign_in @member
    get community_path(@community) # first visit: everything read from here
    @community.breaths.create!(user: @owner, body: "General news")
    2.times { |i| @community.breaths.create!(user: @owner, body: "Win #{i}", channel: wins) }
    @community.breaths.create!(user: @member, body: "My own post is never unread")

    get communities_path
    assert_select "[data-testid=community-unread]", text: "3 new"

    get community_path(@community, channel: wins.slug)
    assert_select "[data-testid=unread-wins]", text: "2"
    assert_select ".cm-post.is-new", 2
    get community_path(@community, channel: wins.slug)
    assert_select "[data-testid=unread-wins]", 0, "opening the channel read it"
    assert_select "[data-testid=unread-general]", text: "1"

    get community_path(@community)
    get community_path(@community)
    assert_select "[data-testid=unread-general]", 0
  end

  test "a link the browser only preloads does not mark anything read" do
    sign_in @member
    get community_path(@community)
    @community.breaths.create!(user: @owner, body: "News")
    get community_path(@community), headers: { "Sec-Purpose" => "prefetch" }
    get community_path(@community, tab: "members")
    assert_select "[data-testid=unread-general]", text: "1"
  end

  # ── Editing, search, saved ──────────────────────────────────────────

  test "only the writer edits a post or a reply, and it is marked edited" do
    reply = @general.replies.create!(user: @member, body: "Thnaks")
    sign_in @member
    patch community_breath_reply_path(@community, @general, reply), params: { community_reply: { body: "Thanks" } }
    assert_equal "Thanks", reply.reload.body
    assert reply.edited?

    patch community_breath_path(@community, @general), params: { community_breath: { body: "Hijacked" } }
    assert_equal "Welcome, everyone.", @general.reload.body

    sign_in @owner
    patch community_breath_path(@community, @general), params: { community_breath: { body: "Welcome, all." } }
    assert_equal "Welcome, all.", @general.reload.body
    get community_path(@community)
    assert_select "#cw-post-#{@general.id} .cm-post-head", text: /edited/
  end

  test "search finds posts by their words and by their replies" do
    target = @community.breaths.create!(user: @owner, body: "Choir practice moved to Thursday")
    other = @community.breaths.create!(user: @owner, body: "Lunch")
    other.replies.create!(user: @member, body: "Is the choir singing after?")
    sign_in @member
    get community_path(@community, q: "choir")
    assert_select "[data-testid=filter-note]", text: /2 messages/
    assert_select "#cw-post-#{target.id}"
    assert_select "#cw-post-#{other.id}"
    assert_select "#cw-post-#{@general.id}", 0
    get community_path(@community, q: "100%_")
    assert_select ".cm-post", 0
  end

  test "saving a post keeps it under Saved, for that person only" do
    sign_in @member
    post save_community_breath_path(@community, @general), as: :turbo_stream
    assert_response :success
    get community_path(@community, saved: 1)
    assert_select "#cw-post-#{@general.id} .cch-save.is-on"
    sign_in @other
    get community_path(@community, saved: 1)
    assert_select ".cm-post", 0
    sign_in @member
    post save_community_breath_path(@community, @general)
    assert_equal 0, CommunitySave.count
  end

  # ── Roles ───────────────────────────────────────────────────────────

  test "the owner names admins; an admin names moderators but not admins" do
    sign_in @admin
    patch member_role_community_path(@community, user_id: @member.id), params: { role: "moderator" }
    assert membership(@member).moderator?
    patch member_role_community_path(@community, user_id: @member.id), params: { role: "admin" }
    assert membership(@member).moderator?, "an admin cannot make an admin"
    patch member_role_community_path(@community, user_id: @owner.id), params: { role: "member" }
    assert membership(@owner).owner?

    sign_in @owner
    patch member_role_community_path(@community, user_id: @member.id), params: { role: "admin" }
    assert membership(@member).admin?

    sign_in @mod
    patch member_role_community_path(@community, user_id: @other.id), params: { role: "moderator" }
    assert membership(@other).member?, "a moderator does not hand out roles"
  end

  test "moderators pin and remove posts; members cannot" do
    post_by_member = @community.breaths.create!(user: @member, body: "Off topic")
    sign_in @other
    post pin_community_breath_path(@community, @general)
    assert_not @general.reload.pinned?
    delete community_breath_path(@community, post_by_member)
    assert CommunityBreath.exists?(post_by_member.id)

    sign_in @mod
    post pin_community_breath_path(@community, @general)
    assert @general.reload.pinned?
    delete community_breath_path(@community, post_by_member)
    assert_not CommunityBreath.exists?(post_by_member.id)
  end

  test "an admin runs channels and members, but only the owner deletes the community or removes an admin" do
    sign_in @admin
    post community_channels_path(@community), params: { community_channel: { name: "Notices", posting: "leaders" } }
    assert @community.channels.find_by!(name: "Notices").announcements?
    delete remove_member_community_path(@community, user_id: @other.id)
    assert_not @community.member?(@other)
    delete community_path(@community)
    assert Community.exists?(@community.id)

    @community.community_memberships.create!(user: @other, role: :admin)
    delete remove_member_community_path(@community, user_id: @other.id)
    assert @community.reload.community_memberships.exists?(user_id: @other.id)
  end

  # ── Announcement-only and private channels ──────────────────────────

  test "in an announcement channel only leaders post, but everyone replies" do
    notices = @community.channels.create!(name: "Notices", posting: :leaders)
    sign_in @member
    assert_no_difference -> { @community.breaths.count } do
      post community_breaths_path(@community), params: { community_breath: { body: "Me too", channel: notices.slug } }
    end
    get community_path(@community, channel: notices.slug)
    assert_select "[data-testid=announce-note]"
    assert_select "#cm-compose", 0

    sign_in @mod
    post community_breaths_path(@community), params: { community_breath: { body: "Service is at 9", channel: notices.slug } }
    notice = notices.breaths.last
    sign_in @member
    post community_breath_replies_path(@community, notice), params: { community_reply: { body: "Amen" } }
    assert_equal 1, notice.replies.count
  end

  test "a private channel is invisible to people not in it, everywhere" do
    leaders = @community.channels.create!(name: "Leaders", private: true)
    leaders.set_people!([ @mod.id ])
    secret = nil
    assert_no_difference -> { alerts(@member, :community_breath) } do
      assert_difference -> { alerts(@mod, :community_breath) }, 1 do
        secret = @community.breaths.create!(user: @owner, body: "Budget talk @cc_member", channel: leaders)
      end
    end
    assert_equal 0, alerts(@member, :community_mention), "someone outside the channel is not alerted by a mention in it"

    sign_in @member
    get community_path(@community)
    assert_select "[data-testid=channel-leaders]", 0
    assert_select "#cw-post-#{secret.id}", 0
    get community_path(@community, q: "budget")
    assert_select ".cm-post", 0
    get community_breath_path(@community, secret)
    assert_response :not_found
    post community_breath_replies_path(@community, secret), params: { community_reply: { body: "Let me in" } }
    assert_response :not_found
    post react_community_breath_path(@community, secret), params: { emoji: "👍" }
    assert_response :not_found
    post community_breaths_path(@community), params: { community_breath: { body: "Sneak", channel: leaders.slug } }
    assert_nil @community.breaths.find_by(body: "Sneak")&.channel_id, "posting to a channel you cannot see lands in General"
    assert_equal 0, membership(@member).unread_counts[leaders.id]

    sign_in @mod
    get community_path(@community, channel: leaders.slug)
    assert_select "#cw-post-#{secret.id}"
    sign_in @admin
    get community_path(@community, channel: leaders.slug)
    assert_select "#cw-post-#{secret.id}", 1, "admins see every channel"
  end

  test "the owner sets who is in a private channel, and removing it removes its posts" do
    room = @community.channels.create!(name: "Workers")
    sign_in @owner
    patch community_channel_path(@community, room), params: { community_channel: { private: "1", posting: "everyone" } }
    patch community_channel_path(@community, room), params: { community_channel: { private: "1", people_sent: "1", people: [ @member.id, @outsider.id ] } }
    assert_equal [ @member.id ], room.reload.channel_members.pluck(:user_id), "only members of the community can be added"

    inside = @community.breaths.create!(user: @member, body: "Rota", channel: room)
    delete community_channel_path(@community, room)
    assert_not CommunityBreath.exists?(inside.id)

    sign_in @member
    post community_channels_path(@community), params: { community_channel: { name: "Mine" } }
    assert_nil @community.channels.find_by(name: "Mine")
  end

  # ── Alerts ──────────────────────────────────────────────────────────

  test "each member chooses how much they hear" do
    sign_in @member
    patch alerts_community_path(@community), params: { community_membership: { notify: "mentions" } }
    assert membership(@member).notify_mentions?
    membership(@other).update!(notify: :muted)

    assert_no_difference -> { alerts(@member, :community_breath) + alerts(@other, :community_breath) } do
      @community.breaths.create!(user: @owner, body: "General post")
    end
    assert_difference -> { alerts(@member, :community_mention) }, 1 do
      assert_no_difference -> { alerts(@other, :community_mention) } do
        @community.breaths.create!(user: @owner, body: "Thanks @cc_member and @cc_other")
      end
    end
  end

  test "muting one channel stops its posts but not mentions" do
    wins = @community.channels.create!(name: "Wins")
    sign_in @member
    post mute_community_channel_path(@community, wins)
    assert membership(@member).channel_muted?(wins)
    assert_no_difference -> { alerts(@member, :community_breath) } do
      @community.breaths.create!(user: @owner, body: "A win", channel: wins)
    end
    assert_difference -> { alerts(@member, :community_mention) }, 1 do
      @community.breaths.create!(user: @owner, body: "Well done @cc_member", channel: wins)
    end
    assert_difference -> { alerts(@member, :community_breath) }, 1 do
      @community.breaths.create!(user: @owner, body: "Elsewhere")
    end
    post mute_community_channel_path(@community, wins)
    assert_not membership(@member).channel_muted?(wins)
  end

  test "@everyone from a leader alerts the whole group; from a member it is just text" do
    assert_difference -> { Notification.where(notification_type: :community_mention).count }, 4 do
      @community.breaths.create!(user: @mod, body: "@everyone service moved to 10am")
    end
    assert_no_difference -> { Notification.where(notification_type: :community_mention).count } do
      @community.breaths.create!(user: @member, body: "@everyone look at me")
    end
    sign_in @member
    get community_path(@community)
    assert_select ".cw-mention.is-everyone", 1
  end

  # ── Files, polls, events ────────────────────────────────────────────

  test "a post carries documents and voice notes, but not programs" do
    sign_in @member
    pdf = Rack::Test::UploadedFile.new(StringIO.new("%PDF-1.4 notes"), "application/pdf", original_filename: "sermon-notes.pdf")
    voice = Rack::Test::UploadedFile.new(StringIO.new("ID3 audio"), "audio/mpeg", original_filename: "voice-note.mp3")
    post community_breaths_path(@community), params: { community_breath: { body: "", files: [ pdf, voice ] } }
    created = @community.breaths.order(:id).last
    assert_equal 2, created.files.count
    get community_path(@community)
    assert_select "#cw-post-#{created.id} [data-testid=post-files] a.cch-file-link", text: /sermon-notes.pdf/
    assert_select "#cw-post-#{created.id} audio", 1

    program = Rack::Test::UploadedFile.new(StringIO.new("MZ"), "application/x-msdownload", original_filename: "setup.exe")
    assert_no_difference -> { @community.breaths.count } do
      post community_breaths_path(@community), params: { community_breath: { body: "Run this", files: [ program ] } }
    end
  end

  test "a poll: one vote each, changeable, and closable by the asker" do
    sign_in @owner
    post community_breaths_path(@community), params: { community_breath: { body: "Which day for the retreat?", poll_options: [ "Friday", "Saturday", "", "" ] } }
    asked = @community.breaths.order(:id).last
    friday, saturday = asked.poll.options.to_a
    assert_equal %w[Friday Saturday], [ friday.text, saturday.text ]

    assert_no_difference -> { @community.breaths.count } do
      post community_breaths_path(@community), params: { community_breath: { body: "One option?", poll_options: [ "Only" ] } }
    end

    sign_in @member
    post vote_community_breath_path(@community, asked, option: friday.id), as: :turbo_stream
    assert_response :success
    post vote_community_breath_path(@community, asked, option: saturday.id)
    assert_equal [ 0, 1 ], [ friday.reload.votes_count, saturday.reload.votes_count ]
    get community_path(@community)
    assert_select "#cw-post-#{asked.id} .cpl-option.is-mine .cpl-text", text: "Saturday"
    post vote_community_breath_path(@community, asked, option: saturday.id)
    assert_equal 0, saturday.reload.votes_count, "voting the same again takes it back"

    post close_poll_community_breath_path(@community, asked)
    assert_not asked.poll.reload.closed?, "a member cannot close someone else's poll"
    sign_in @owner
    post close_poll_community_breath_path(@community, asked)
    assert asked.poll.reload.closed?
    sign_in @member
    post vote_community_breath_path(@community, asked, option: friday.id)
    assert_equal 0, friday.reload.votes_count
  end

  test "events: added by any member, answered by all, reminded once" do
    sign_in @member
    starts = 40.minutes.from_now.utc
    assert_difference -> { alerts(@owner, :community_event) }, 1 do
      post community_events_path(@community), params: { community_event: { title: "Prayer meeting", location: "Main hall", starts_at_utc: starts.iso8601 } }
    end
    event = @community.events.last
    assert_in_delta starts, event.starts_at, 1.second
    assert_equal "going", event.rsvps.find_by(user: @member).answer

    sign_in @other
    post rsvp_community_event_path(@community, event, answer: "maybe"), as: :turbo_stream
    assert_response :success
    get community_path(@community, tab: "events")
    assert_select "##{dom_id(event)} [data-testid=rsvp-maybe].is-on"
    assert_select "[data-testid=tab-events] .csl-num", text: "1"

    assert_difference -> { Notification.where(notification_type: :community_event_reminder).count }, 2 do
      CommunityEventReminderJob.perform_now
      CommunityEventReminderJob.perform_now
    end

    delete community_event_path(@community, event)
    assert CommunityEvent.exists?(event.id), "only the person who added it, or staff, removes it"
    sign_in @mod
    delete community_event_path(@community, event)
    assert_not CommunityEvent.exists?(event.id)

    sign_in @member
    post community_events_path(@community), params: { community_event: { title: "", starts_at: "" } }
    assert_equal 0, @community.events.count
  end

  # ── The workspace: channels down the side, message box at the bottom ─

  test "a channel reads oldest first with the message box after the messages" do
    later = @community.breaths.create!(user: @member, body: "Second thing said")
    sign_in @member
    get community_path(@community)
    assert_select "[data-testid=community-shell] .csl-side [data-testid=channel-general].is-on"
    assert_operator response.body.index("cw-post-#{@general.id}"), :<, response.body.index("cw-post-#{later.id}")
    assert_operator response.body.index("cw-post-#{later.id}"), :<, response.body.index('id="cm-compose"')
    assert_select ".csl-day", 1
  end

  test "sending from the message box adds the message without leaving the page" do
    sign_in @member
    assert_difference -> { @community.breaths.count }, 1 do
      post community_breaths_path(@community), params: { live: 1, community_breath: { body: "Straight in" } }, as: :turbo_stream
    end
    assert_response :success
    assert_select "turbo-stream[action=append][target=cw-posts] template .cm-post", text: /Straight in/

    post community_breath_replies_path(@community, @general), params: { community_reply: { body: "And a reply" } }, as: :turbo_stream
    assert_response :success
    assert_select "turbo-stream[action=replace][target=?] template details.cth-thread[open]", "cw-post-#{@general.id}"
  end

  test "someone newly mentioned in an edit is alerted, once" do
    breath = @community.breaths.create!(user: @owner, body: "Thanks @#{@member.username}")
    before = alerts(@member, :community_mention)
    assert_difference -> { alerts(@other, :community_mention) }, 1 do
      breath.update!(body: "Thanks @#{@member.username} and @#{@other.username}", edited_at: Time.current)
    end
    assert_equal before, alerts(@member, :community_mention), "already alerted: not again"
    assert_no_difference -> { alerts(@other, :community_mention) } do
      breath.update!(body: "Thanks @#{@member.username} and @#{@other.username}!", edited_at: Time.current)
    end
  end

  test "none of this is open to someone outside the community" do
    sign_in @outsider
    [
      -> { get community_breath_path(@community, @general) },
      -> { patch community_breath_path(@community, @general), params: { community_breath: { body: "x" } } },
      -> { post save_community_breath_path(@community, @general) },
      -> { post community_events_path(@community), params: { community_event: { title: "x", starts_at: "2027-01-01T10:00" } } },
      -> { patch alerts_community_path(@community), params: { community_membership: { notify: "muted" } } },
      -> { patch member_role_community_path(@community, user_id: @member.id), params: { role: "admin" } },
      -> { post community_channels_path(@community), params: { community_channel: { name: "x" } } }
    ].each do |request|
      request.call
      assert_redirected_to communities_path
    end
    assert_equal "Welcome, everyone.", @general.reload.body
    assert_equal 0, CommunityEvent.count + CommunitySave.count
  end
end
