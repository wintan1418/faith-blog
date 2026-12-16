# frozen_string_literal: true

require "test_helper"

# What sets a community apart from a group chat: the catch-up, must-reads,
# saying hello, the leader's pulse, check-in and sign-up lists, groups, the
# public page with requests to join, and bringing a WhatsApp chat across.
class CommunityEdgeTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @owner, @admin, @member, @other, @outsider = %w[ce_owner ce_admin ce_member ce_other ce_outsider].map do |name|
      create_member(name, welcomed_at: Time.current, tour_completed_at: Time.current)
    end
    @community = Community.create!(name: "Edge Chapel", kind: :church, owner: @owner)
    { @owner => :owner, @admin => :admin, @member => :member, @other => :member }.each do |user, role|
      @community.community_memberships.create!(user: user, role: role, created_at: 2.months.ago)
    end
    @general = @community.breaths.create!(user: @owner, body: "Welcome, everyone.")
  end

  def membership(user) = @community.community_memberships.find_by!(user: user)
  def alerts(user, type) = Notification.where(user: user, notification_type: type).count

  # ── Catch up ────────────────────────────────────────────────────────

  test "the catch-up picks what matters out of everything unread" do
    sign_in @member
    get community_path(@community) # first visit: nothing before this is unread
    12.times { |i| @community.breaths.create!(user: @other, body: "Small talk #{i}") }
    mention = @community.breaths.create!(user: @owner, body: "Can @#{@member.username} lead on Sunday?")
    busy = @community.breaths.create!(user: @other, body: "Who is bringing chairs?")
    2.times { |i| busy.replies.create!(user: @owner, body: "Me #{i}") }
    poll = @community.breaths.build(user: @owner, body: "Which day?")
    poll.build_poll.tap { |p| %w[Friday Saturday].each_with_index { |t, i| p.options.build(text: t, position: i) } }
    poll.save!
    must = @community.breaths.create!(user: @owner, body: "Service moves to 8am this week")
    must.must_read!(by: @owner)

    catch_up = Community::CatchUp.new(membership(@member))
    assert_equal 16, catch_up.unread_total
    assert catch_up.worth_it?
    assert_equal %i[must_read mention poll busy], catch_up.items.map(&:kind)
    assert_equal [ must, mention, poll, busy ], catch_up.items.map(&:breath)

    get community_path(@community, tab: "catchup")
    assert_select "[data-testid=catch-up] .cxe-big", "16"
    assert_select ".cxe-pick", 4
    assert_select ".cxe-pick.is-must_read .cxe-why", "Marked must-read"

    get community_path(@community)
    assert_select "[data-testid=catch-up-banner]", text: /You missed\s+16 messages/

    post read_all_community_path(@community)
    assert_equal 0, membership(@member).reload.unread_total
  end

  # ── Must-read ───────────────────────────────────────────────────────

  test "a must-read stays on top for each person until they tap Seen, and leaders see who has not" do
    sign_in @member
    post must_read_community_breath_path(@community, @general)
    assert_not @general.reload.must_read?, "a member cannot mark one"

    sign_in @owner
    assert_difference -> { alerts(@member, :community_must_read) }, 1 do
      post must_read_community_breath_path(@community, @general)
    end
    assert @general.reload.must_read?
    get community_path(@community)
    assert_select "[data-testid=must-read]", 0, "the writer has seen their own"
    assert_select "#cw-post-#{@general.id} [data-testid=seen-by] summary", "3 people still to see this"

    sign_in @member
    get community_path(@community)
    assert_select "[data-testid=must-read] .cxe-must-text", text: /Welcome, everyone/
    assert_select "#cw-post-#{@general.id}.is-must [data-testid=post-seen]"
    post ack_community_breath_path(@community, @general), as: :turbo_stream
    assert_select "turbo-stream[action=remove][target=?]", "must-read-#{@general.id}"
    get community_path(@community)
    assert_select "[data-testid=must-read]", 0

    sign_in @owner
    get community_path(@community)
    assert_select "#cw-post-#{@general.id} [data-testid=seen-by] summary", "2 people still to see this"
    delete must_read_community_breath_path(@community, @general)
    assert_not @general.reload.must_read?
    assert_equal 0, @general.acks.count
  end

  # ── Saying hello ────────────────────────────────────────────────────

  test "a new member is asked to say hello, and it goes into introductions" do
    intros = @community.channels.create!(name: "Introductions")
    newcomer = create_member("ce_newcomer", welcomed_at: Time.current, tour_completed_at: Time.current)
    @community.community_memberships.create!(user: newcomer)
    sign_in newcomer
    get community_path(@community)
    assert_select "[data-testid=say-hello]"

    post intro_community_path(@community), params: { body: "Hi, I'm new. I play the keys." }
    breath = @community.breaths.order(:id).last
    assert_equal intros, breath.channel
    assert_redirected_to community_path(@community, channel: intros.slug, anchor: "cw-post-#{breath.id}")
    assert membership(newcomer).introduced?
    get community_path(@community)
    assert_select "[data-testid=say-hello]", 0

    sign_in @member # here for two months: not asked
    get community_path(@community)
    assert_select "[data-testid=say-hello]", 0
  end

  test "the invite tells people their phone number is not shown" do
    sign_in @owner
    get community_path(@community, tab: "about")
    assert_select "[data-testid=number-privacy]", text: /phone number/
    assert_match(/phone number/, @community.starter_kit.messages("https://x.test/c/1").first[:body])
    sign_out @owner
    get community_invite_path(code: @community.invite_code)
    assert_match "Your phone number stays yours", response.body
  end

  # ── The leader's pulse ──────────────────────────────────────────────

  test "the pulse shows leaders who went quiet, who has not said hello and what got no response" do
    membership(@member).update_columns(last_seen_at: 5.weeks.ago)
    membership(@other).update_columns(last_seen_at: 2.days.ago)
    newcomer = create_member("ce_fresh")
    @community.community_memberships.create!(user: newcomer)
    @community.prayers.create!(user: @other, title: "My interview on Friday", created_at: 3.days.ago)

    pulse = Community::Pulse.new(@community)
    assert_equal [ @member ], pulse.quiet.map(&:user) - [ @admin ]
    assert_equal [ newcomer ], pulse.silent_newcomers.map(&:user)
    assert_equal [ "My interview on Friday" ], pulse.uncarried_prayers.map(&:title)
    assert pulse.needs_attention?

    sign_in @admin
    get community_path(@community, tab: "pulse")
    assert_select "[data-testid=pulse-quiet]", text: /#{@member.username}/
    assert_select "[data-testid=pulse-newcomers]", text: /ce_fresh/
    assert_select "[data-testid=pulse-prayers]", text: /My interview on Friday/

    sign_in @member
    get community_path(@community, tab: "pulse")
    assert_select "[data-testid=pulse]", 0, "members never see the pulse"
    assert_select "[data-testid=tab-pulse]", 0

    assert_difference -> { alerts(@owner, :community_pulse) }, 1 do
      assert_no_difference -> { alerts(@member, :community_pulse) } do
        CommunityPulseJob.perform_now
      end
    end
  end

  # ── Events: sign-up list and check-in ───────────────────────────────

  test "an event's sign-up list is taken line by line, and people are checked in on the day" do
    sign_in @member
    post community_events_path(@community), params: { community_event: { title: "Thanksgiving dinner", starts_at: 1.hour.from_now.utc.iso8601,
                                                                           slots: "Bring drinks\n\nLead worship\n" } }
    event = @community.events.last
    assert_equal [ "Bring drinks", "Lead worship" ], event.slots.map(&:label)
    drinks = event.slots.first

    sign_in @other
    post slot_community_event_path(@community, event, slot_id: drinks.id)
    assert_equal @other, drinks.reload.user
    sign_in @admin
    get community_path(@community, tab: "events")
    assert_select "[data-testid=event-slots]", text: /1 of 2 taken/
    assert_select "[data-testid=event-checkin]"

    post checkin_community_event_path(@community, event, user_id: @other.id)
    assert event.reload.checked_in?(@other)
    assert_equal 1, event.checked_in_count
    post checkin_community_event_path(@community, event, user_id: @other.id)
    assert_not event.reload.checked_in?(@other), "tapping again takes it back"

    sign_in @other # not a leader, did not add the event
    post checkin_community_event_path(@community, event, user_id: @other.id)
    assert_not event.reload.checked_in?(@other)
    post slot_community_event_path(@community, event, slot_id: drinks.id)
    assert_nil drinks.reload.user, "you can give your own line back"
  end

  # ── Groups ──────────────────────────────────────────────────────────

  test "a leader starts a group inside the community and members walk in" do
    sign_in @member
    post groups_community_path(@community), params: { name: "Hijack" }
    assert_equal 0, @community.groups.count

    sign_in @admin
    post groups_community_path(@community), params: { name: "Lekki cell group", leader_id: @other.id }
    group = @community.groups.first
    assert_equal "Lekki cell group", group.name
    assert group.owned_by?(@other)
    assert group.leader?(@admin)
    post groups_community_path(group), params: { name: "Nested" }
    assert_equal 0, group.groups.count, "a group has no groups of its own"

    sign_in @member
    get community_path(@community, tab: "groups")
    assert_select "[data-testid=group]", text: /Lekki cell group/
    assert_select "[data-testid=join-group]"
    post join_group_community_path(@community, group_slug: group.slug)
    assert group.member?(@member)
    get community_path(group)
    assert_select "[data-testid=parent-community]", text: /Part of Edge Chapel/

    sign_in @outsider
    post join_group_community_path(@community, group_slug: group.slug)
    assert_not group.member?(@outsider), "only members of the community above can walk in"
  end

  # ── The public page ─────────────────────────────────────────────────

  test "a public page exists only when switched on, shows nothing from inside, and joining needs a leader's yes" do
    get community_page_path(@community.slug)
    assert_redirected_to root_path

    sign_in @member
    patch settings_community_path(@community), params: { community: { public_page: "1" } }
    assert_not @community.reload.public_page?, "only leaders change settings"
    sign_in @owner
    patch settings_community_path(@community), params: { community: { public_page: "1", accent: "coral", meeting_times: "Sundays 9am", location: "Lagos" } }
    assert @community.reload.public_page?
    assert_equal "coral", @community.accent
    sign_out @owner

    get community_page_path(@community.slug)
    assert_response :success
    assert_select "[data-testid=community-page].is-accent-coral h1", "Edge Chapel"
    assert_match "Sundays 9am", response.body
    assert_no_match "Welcome, everyone.", response.body
    assert_no_match @member.username, response.body
    assert_select "[data-testid=page-sign-up]"

    sign_in @outsider
    assert_difference -> { alerts(@owner, :community_join_request) }, 1 do
      post community_page_request_path(@community.slug), params: { note: "I moved to the area" }
    end
    assert_not @community.member?(@outsider)
    get community_page_path(@community.slug)
    assert_select "[data-testid=request-pending]"

    sign_in @member
    request = @community.join_requests.first
    post accept_request_community_path(@community, request_id: request.id)
    assert_not @community.member?(@outsider), "a member cannot let people in"

    sign_in @admin
    get community_path(@community, tab: "members")
    assert_select "[data-testid=join-requests]", text: /I moved to the area/
    assert_difference -> { alerts(@outsider, :community_join_accepted) }, 1 do
      post accept_request_community_path(@community, request_id: request.id)
    end
    assert @community.member?(@outsider)
    assert_equal 0, @community.join_requests.count
  end

  # ── WhatsApp import ─────────────────────────────────────────────────

  test "a WhatsApp export comes across with names and dates, numbers masked, and nobody alerted" do
    export = <<~CHAT
      [13/01/2024, 09:15:02] Ada Obi: Good morning church
      [13/01/2024, 09:16:40] +234 803 555 0142: Morning! Is rehearsal still on?
      It was moved last week.
      [13/01/2024, 09:17:00] Ada Obi: \u200eimage omitted
      [14/01/2024, 18:02:11] Tunde: Yes, 6pm
      [14/01/2024, 18:03:00] Messages and calls are end-to-end encrypted.
    CHAT
    file = Rack::Test::UploadedFile.new(StringIO.new(export), "text/plain", original_filename: "_chat.txt")

    sign_in @member
    post import_chat_community_path(@community), params: { file: file }
    assert_equal 1, @community.breaths.count, "only leaders import"

    sign_in @owner
    file = Rack::Test::UploadedFile.new(StringIO.new(export), "text/plain", original_filename: "_chat.txt")
    assert_no_difference -> { Notification.count } do
      post import_chat_community_path(@community), params: { file: file }
    end
    channel = @community.channels.find_by!(name: "WhatsApp history")
    imported = channel.breaths.order(:created_at)
    assert_equal [ "Ada Obi", "Member ••42", "Tunde" ], imported.map(&:imported_name)
    assert_equal "Morning! Is rehearsal still on?\nIt was moved last week.", imported.second.body
    assert_equal Time.utc(2024, 1, 13, 9, 15, 2), imported.first.created_at
    assert_no_match(/0142|803/, imported.map(&:body).join + imported.map(&:imported_name).join.delete("42"))

    follow_redirect!
    assert_select ".csl-msg .cm-post-head strong", "Ada Obi"
    assert_select ".cxe-from", minimum: 1
    assert_select ".cch-edit", 0, "nobody edits a message that was brought across"
  end

  test "the Android layout and month-first dates are read too" do
    parser = Community::WhatsappImport.new(@community, by: @owner)
    messages = parser.parse("1/13/24, 9:15 PM - Ada: Evening all\n1/14/24, 7:02 AM - Tunde: Morning\n1/14/24, 7:03 AM - Ada added Sam\n")
    assert_equal [ [ "Ada", Time.utc(2024, 1, 13, 21, 15) ], [ "Tunde", Time.utc(2024, 1, 14, 7, 2) ] ], messages.map { |m| [ m.name, m.at ] }
  end

  # ── A long channel stays light ──────────────────────────────────────

  test "a long channel opens on its latest page, and older pages load before it with no layout" do
    now = Time.current
    rows = (1..95).map { |i| { community_id: @community.id, user_id: @other.id, body: "Message #{i}", created_at: now - (100 - i).minutes, updated_at: now } }
    CommunityBreath.insert_all(rows)

    sign_in @member
    get community_path(@community)
    assert_select ".csl-msg", CommunitiesController::PAGE
    assert_select ".csl-msg .cw-text", text: "Message 95"
    assert_select ".csl-msg .cw-text", text: "Message 55", count: 0
    oldest = css_select(".csl-older").first
    assert oldest, "a loader for earlier messages"
    assert_select "script#community-mention-data", 1
    assert_select "[data-community-mention-people-value]", 0, "the @ list is on the page once, not on every reply box"
    assert_select ".cth-picker-menu", 1, "one emoji picker for the whole page"
    assert_select ".csl-msg .cth-add", CommunitiesController::PAGE
    assert_select "#cw-posts form:not(.cth-reply-form)", 0, "a message's tools share one form instead of each having its own"

    get older_community_path(@community, before: oldest["data-before"])
    assert_response :success
    assert_no_match(/<html/, response.body)
    assert_select ".csl-msg", CommunitiesController::PAGE
    assert_select ".csl-msg .cw-text", text: "Message 55"
    page_two = css_select(".csl-older").first

    get older_community_path(@community, before: page_two["data-before"])
    assert_select ".csl-msg", 16 # 95 + the welcome message, less two pages
    assert_select ".csl-older", 0
    assert_select "[data-testid=channel-start]", 1
  end

  test "a link to an old message fetches everything down to it in one go" do
    now = Time.current
    CommunityBreath.insert_all((1..90).map { |i| { community_id: @community.id, user_id: @other.id, body: "Message #{i}", created_at: now - (100 - i).minutes, updated_at: now } })
    newest_loaded = @community.breaths.order(:created_at).last(CommunitiesController::PAGE).first
    target = @community.breaths.find_by!(body: "Message 3")

    sign_in @member
    get older_community_path(@community, before: newest_loaded.id, until: target.id)
    assert_select "#cw-post-#{target.id}", 1
    assert_select ".csl-msg .cw-text", text: "Message 49"
  end

  test "older messages stay private to members" do
    sign_in @outsider
    get older_community_path(@community, before: @general.id)
    assert_redirected_to communities_path
  end

  # ── Slack import ────────────────────────────────────────────────────

  def slack_export
    files = {
      "users.json" => [ { id: "U1", name: "ada", real_name: "Ada Obi" }, { id: "U2", name: "tunde", profile: { real_name: "Tunde Bakare" } } ],
      "channels.json" => [ { id: "C1", name: "general" }, { id: "C2", name: "engineering" }, { id: "C3", name: "random-stuff" } ],
      "groups.json" => [ { id: "G1", name: "leads" } ],
      "dms.json" => [ { id: "D1", members: %w[U1 U2] } ],
      "general/2024-01-13.json" => [
        { type: "message", user: "U1", text: "Morning <@U2>, see <https://example.com/doc|the doc> &amp; <#C2|engineering>", ts: "1705136100.000100" },
        { type: "message", subtype: "channel_join", user: "U2", text: "<@U2> has joined the channel", ts: "1705136150.000100" },
        { type: "message", user: "U2", text: "Who's on call?", ts: "1705136200.000100", thread_ts: "1705136200.000100", reply_count: 1 }
      ],
      "general/2024-01-14.json" => [
        { type: "message", user: "U1", text: "Me, this week", ts: "1705222600.000100", thread_ts: "1705136200.000100" }
      ],
      "engineering/2024-01-13.json" => [ { type: "message", user: "U2", text: "Deploy is green", ts: "1705136300.000100",
                                           files: [ { name: "graph.png", title: "Build graph" } ] } ],
      "random-stuff/2024-01-13.json" => [ { type: "message", user: "U1", text: "Lunch? :pray::skin-tone-3: :tada: :not_an_emoji:", ts: "1705136400.000100" } ],
      "leads/2024-01-13.json" => [ { type: "message", user: "U1", text: "Salaries next week", ts: "1705136500.000100" } ],
      "D1/2024-01-13.json" => [ { type: "message", user: "U1", text: "a private DM", ts: "1705136600.000100" } ]
    }
    buffer = Zip::OutputStream.write_buffer do |zip|
      files.each { |name, data| zip.put_next_entry(name) && zip.write(data.to_json) }
    end
    Rack::Test::UploadedFile.new(StringIO.new(buffer.string), "application/zip", true, original_filename: "Wintech Slack export.zip")
  end

  test "a leader brings a Slack workspace across: channels by name, threads kept, nobody alerted, DMs left out" do
    engineering = @community.channels.create!(name: "Engineering")

    sign_in @member
    post import_chat_community_path(@community), params: { file: slack_export }
    assert_equal 0, @community.breaths.where(imported_from: "slack").count, "only leaders import"

    sign_in @owner
    assert_no_difference -> { Notification.count } do
      post import_chat_community_path(@community), params: { file: slack_export }
    end
    assert_match(/5 messages and 1 thread reply from 2 people into/, flash[:notice])

    general = @community.breaths.where(channel_id: nil, imported_from: "slack").order(:created_at)
    assert_equal [ "Ada Obi", "Tunde Bakare" ], general.map(&:imported_name)
    assert_equal "Morning @Tunde Bakare, see the doc (https://example.com/doc) & #engineering", general.first.body
    assert_equal Time.utc(2024, 1, 13, 8, 55), general.first.created_at.change(usec: 0)

    thread = general.second
    assert_equal 1, thread.reload.replies_count
    assert_equal [ [ "Ada Obi", "Me, this week" ] ], thread.replies.map { |r| [ r.imported_name, r.body ] }

    assert_equal "Deploy is green\n📎 Build graph", engineering.breaths.sole.body, "an existing channel is used, files are named"
    assert_equal "Lunch? 🙏 🎉 :not_an_emoji:", @community.channels.find_by!(slug: "random-stuff").breaths.sole.body
    leads = @community.channels.find_by!(slug: "leads")
    assert leads.private?, "a private Slack channel stays private"
    assert_no_match(/private DM/, CommunityBreath.where(community: @community).pluck(:body).join)

    get community_path(@community)
    assert_select ".cxe-from", text: "from Slack", minimum: 1
    assert_select ".cth-reply strong", "Ada Obi"
    assert_select "[data-testid=edit-reply]", 0, "nobody edits a reply that was brought across"
  end

  test "a zip that isn't a Slack export is turned away kindly" do
    buffer = Zip::OutputStream.write_buffer { |zip| zip.put_next_entry("notes.txt") && zip.write("hello") }
    file = Rack::Test::UploadedFile.new(StringIO.new(buffer.string), "application/zip", true, original_filename: "notes.zip")
    sign_in @owner
    assert_no_difference -> { CommunityBreath.count } do
      post import_chat_community_path(@community), params: { file: file }
    end
    assert flash[:alert].present?
  end

  # ── Home ────────────────────────────────────────────────────────────

  test "home shows the community at a glance in its own colour" do
    @community.update!(accent: "violet", meeting_times: "Sundays 9am")
    @community.events.create!(user: @owner, title: "Carol service", starts_at: 2.days.from_now)
    sign_in @member
    get community_path(@community, tab: "home")
    assert_select "[data-testid=community-shell].is-accent-violet"
    assert_select "[data-testid=community-home] .chm-name", "Edge Chapel"
    assert_match "Sundays 9am", response.body
    assert_match "Carol service", response.body
  end

  # ── The website ─────────────────────────────────────────────────────

  test "visitors can read what communities are, and start one after joining" do
    get for_communities_path
    assert_response :success
    assert_select "[data-testid=communities-tour] h1", text: /Your people/
    assert_select "[data-testid=tour-start][href=?]", new_user_registration_path
    assert_select ".ctr-table tbody tr", 7
    assert_select ".ctr img[src^='/communities-tour/']", minimum: 5
    css_select(".ctr img").each { |img| assert Rails.public_path.join(img["src"].delete_prefix("/")).exist?, "#{img['src']} is missing" }
    assert_no_match(/no ads/i, response.body)

    sign_in @member
    get for_communities_path
    assert_select "[data-testid=tour-start][href=?]", communities_path
  end

  test "none of it is open to someone outside the community" do
    sign_in @outsider
    post must_read_community_breath_path(@community, @general)
    post ack_community_breath_path(@community, @general)
    post intro_community_path(@community), params: { body: "Hello" }
    post read_all_community_path(@community)
    post groups_community_path(@community), params: { name: "Mine" }
    assert_not @general.reload.must_read?
    assert_equal 1, @community.breaths.count
    assert_equal 0, @community.groups.count
    get community_path(@community, tab: "pulse")
    assert_redirected_to communities_path
  end
end
