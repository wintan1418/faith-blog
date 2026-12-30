# frozen_string_literal: true

require "test_helper"

# Characterization test for the alert wording, links and icons. Every
# notification type (and the branches inside it) is built here and its
# push/email text, site text, link and icon are compared with
# test/fixtures/files/notification_kinds.yml, recorded before the
# per-type classes (app/models/notification/kinds) replaced the one big case.
#
# Changing an alert's words on purpose? Re-record and review the diff:
#   RECORD_NOTIFICATION_KINDS=1 bin/rails test test/models/notification_kinds_test.rb
class NotificationKindsTest < ActiveSupport::TestCase
  GOLDEN = Rails.root.join("test/fixtures/files/notification_kinds.yml")

  setup do
    travel_to Time.utc(2027, 1, 6, 12)
    @owner = create_member("nk_owner")
    @actor = create_member("nk_actor")
    @page = Page.create!(name: "Grace Chapel", handle: "nkgrace", category: "church", created_by: @owner)
    @church = Community.new(id: 4101, name: "River Hall", slug: "river-hall", kind: "church")
    @team = Community.new(id: 4102, name: "Kuda Team", slug: "kuda-team", kind: "workplace")
    @channel = CommunityChannel.new(id: 4103, slug: "general")
    @room = Room.new(id: 4104, name: "Young Adults", slug: "young-adults")
    @post = Post.new(id: 4105, slug: "a-good-word", user: @owner, title: "A good word")
  end

  teardown { travel_back }

  def note(type, notifiable: nil, actor: @actor, user: @owner, **attrs)
    Notification.new(notification_type: type, notifiable: notifiable, actor: actor, user: user, **attrs)
  end

  # label => notification
  def cases
    {
      # Posts and comments
      "new_comment" => note(:new_comment, notifiable: Comment.new(id: 4201, post: @post)),
      "new_comment/no actor" => note(:new_comment, notifiable: Comment.new(id: 4201, post: @post), actor: nil),
      "comment_reply" => note(:comment_reply, notifiable: Comment.new(id: 4202, post: @post)),
      "comment_reply/no post" => note(:comment_reply, notifiable: Comment.new(id: 4202)),
      "post_featured" => note(:post_featured, notifiable: @post, actor: nil),
      "mentioned" => note(:mentioned, notifiable: @post),
      "mentioned/as page" => note(:mentioned, notifiable: Post.new(id: 4106, slug: "from-page", user: @actor, page: @page), actor: @actor),
      "mentioned/as page no actor" => note(:mentioned, notifiable: Post.new(id: 4106, slug: "from-page", user: @actor, page: @page), actor: nil),
      "post_liked" => note(:post_liked, notifiable: Like.new(id: 4203, likeable: @post)),
      "comment_liked" => note(:comment_liked, notifiable: Like.new(id: 4204, likeable: Comment.new(id: 4205, post: @post))),
      "comment_liked/gone" => note(:comment_liked, notifiable: Like.new(id: 4204)),
      "post_reshared" => note(:post_reshared, notifiable: Reshare.new(id: 4206, post: @post)),
      "breath_from_followee" => note(:breath_from_followee, notifiable: @post),
      "breath_from_followee/milestone" => note(:breath_from_followee, notifiable: Post.new(id: 4107, slug: "new-job", user: @actor,
                                                                                         milestone: Milestone.build(kind: "promotion", title: "Team Lead", org: "Kuda"))),
      "everyone_mention" => note(:everyone_mention, notifiable: @post),
      "thread_new_voice" => note(:thread_new_voice, notifiable: Post.new(id: 4108, slug: "thread-voice")),
      "first_breath" => note(:first_breath, notifiable: @post),
      "prayer_joined" => note(:prayer_joined, notifiable: @post),
      "prayer_answered" => note(:prayer_answered, notifiable: @post, actor: nil),
      "series_new_part" => note(:series_new_part, notifiable: Post.new(id: 4109, slug: "part-3", series: Series.new(id: 4110, title: "Who Is a Teenager?"), series_position: 3)),
      "series_new_part/bare" => note(:series_new_part, notifiable: Post.new(id: 4109, slug: "part-x")),
      "new_post_in_room" => note(:new_post_in_room, notifiable: Post.new(id: 4111, slug: "in-room", room: @room)),
      "new_post_in_room/room" => note(:new_post_in_room, notifiable: @room),

      # Moderation and review
      "post_blocked" => note(:post_blocked, notifiable: @post, actor: nil),
      "post_held_for_review" => note(:post_held_for_review, notifiable: @post, actor: nil),
      "post_moderation_approved" => note(:post_moderation_approved, notifiable: @post, actor: nil),
      "resource_approved" => note(:resource_approved, notifiable: Resource.new(id: 4301), actor: nil),
      "resource_rejected" => note(:resource_rejected, notifiable: Resource.new(id: 4302), actor: nil),
      "content_removed/status" => note(:content_removed, notifiable: Status.new(id: 4303), actor: nil),
      "content_removed/page" => note(:content_removed, notifiable: @page, actor: nil),
      "content_removed/portfolio" => note(:content_removed, notifiable: PortfolioItem.new(id: 4304, title: "A very long portfolio title that will be cut short here"), actor: nil),
      "content_removed/comment" => note(:content_removed, notifiable: Comment.new(id: 4305, post: @post), actor: nil),
      "content_removed/comment no post" => note(:content_removed, notifiable: Comment.new(id: 4305), actor: nil),
      "content_removed/profile" => note(:content_removed, notifiable: @owner, actor: nil),

      # Milestones
      "badge_earned" => note(:badge_earned, notifiable: UserBadge.new(id: 4401, slug: UserBadge::CATALOG.keys.first), actor: nil),
      "badge_earned/unknown slug" => note(:badge_earned, notifiable: UserBadge.new(id: 4401, slug: "made_up_badge"), actor: nil),
      "rank_up" => note(:rank_up, notifiable: SeedRankUp.new(id: 4402, rank_index: 1), actor: @owner),

      # People
      "new_follower" => note(:new_follower, notifiable: @actor),
      "new_follower/deleted" => note(:new_follower, notifiable: @owner, actor: nil),
      "connection_request" => note(:connection_request, notifiable: ConnectionRequest.new(id: 4501)),
      "connection_accepted" => note(:connection_accepted, notifiable: ConnectionRequest.new(id: 4501)),
      "direct_message" => note(:direct_message, notifiable: Message.new(id: 4502, body: "See you  at 7")),
      "direct_message/many" => note(:direct_message, notifiable: Message.new(id: 4503, body: "hi", conversation: waiting_conversation(3))),
      "direct_message/one waiting" => note(:direct_message, notifiable: Message.new(id: 4504, body: "x" * 200, conversation: waiting_conversation(1))),
      "direct_message/deleted" => note(:direct_message, notifiable: Message.new(id: 4505, body: "[deleted]")),
      "direct_message/empty" => note(:direct_message, notifiable: Message.new(id: 4506, body: "")),
      "birthday" => note(:birthday, notifiable: @actor),
      "birthday/no actor" => note(:birthday, notifiable: @owner, actor: nil),
      "contact_shared" => note(:contact_shared, notifiable: ContactShare.new(id: 4507)),
      "skill_endorsed" => note(:skill_endorsed, notifiable: SkillEndorsement.new(id: 4508, skill: "Ruby")),
      "skill_endorsed/no skill" => note(:skill_endorsed, notifiable: SkillEndorsement.new(id: 4508)),
      "status_reaction/many prayer" => note(:status_reaction, notifiable: Status.new(id: 4509, reactions_count: 3, card: "pray")),
      "status_reaction/two" => note(:status_reaction, notifiable: Status.new(id: 4510, reactions_count: 2)),
      "status_reaction/prayed" => note(:status_reaction, notifiable: reacted_status("prayed")),
      "status_reaction/rooting" => note(:status_reaction, notifiable: reacted_status("rooting")),
      "status_reaction/heart" => note(:status_reaction, notifiable: reacted_status("heart")),
      "status_reaction/none" => note(:status_reaction, notifiable: Status.new(id: 4511, reactions_count: 1)),
      "profile_viewed/named" => note(:profile_viewed, notifiable: ProfileView.new(id: 4512, viewer: @actor, viewer_field: "Technology")),
      "profile_viewed/anonymous" => note(:profile_viewed, notifiable: ProfileView.new(id: 4513, viewer: @actor, anonymous: true, viewer_field: "Technology"), actor: nil),
      "profile_viewed/guest" => note(:profile_viewed, notifiable: ProfileView.new(id: 4514), actor: nil),
      "profile_views_weekly" => note(:profile_views_weekly, notifiable: ProfileViewWeek.new(id: 4515, views_count: 7, top_city: "Lagos", top_city_count: 3), actor: nil),
      "people_near_you" => note(:people_near_you, notifiable: NearbyAlert.new(id: 4516, kind: "roundup", people_count: 4)),
      "people_near_you/joined" => note(:people_near_you, notifiable: NearbyAlert.new(id: 4517, kind: "joined", subject: @actor, city_name: "Lagos", mutuals_count: 0)),

      # Communities
      "community_breath" => note(:community_breath, notifiable: CommunityBreath.new(id: 4601, community: @church, channel: @channel)),
      "community_breath/gone" => note(:community_breath, notifiable: CommunityBreath.new(id: 4602)),
      "community_prayer/church" => note(:community_prayer, notifiable: CommunityPrayer.new(id: 4603, community: @church)),
      "community_prayer/workplace" => note(:community_prayer, notifiable: CommunityPrayer.new(id: 4604, community: @team)),
      "community_prayer_answered/church" => note(:community_prayer_answered, notifiable: CommunityPrayer.new(id: 4605, community: @church, user: @actor)),
      "community_prayer_answered/workplace" => note(:community_prayer_answered, notifiable: CommunityPrayer.new(id: 4606, community: @team)),
      "community_joined" => note(:community_joined, notifiable: CommunityMembership.new(id: 4607, community: @church)),
      "community_reply" => note(:community_reply, notifiable: CommunityReply.new(id: 4608, breath: CommunityBreath.new(id: 4609, community: @church, channel: @channel))),
      "community_mention" => note(:community_mention, notifiable: CommunityBreath.new(id: 4610, community: @team)),
      "community_event" => note(:community_event, notifiable: CommunityEvent.new(id: 4611, community: @church, title: "Night of worship and prayer for the whole church family")),
      "community_event_reminder" => note(:community_event_reminder, notifiable: CommunityEvent.new(id: 4612, community: @church, title: "Bible study")),
      "community_event/gone" => note(:community_event, notifiable: CommunityEvent.new(id: 4613)),
      "community_must_read" => note(:community_must_read, notifiable: CommunityBreath.new(id: 4614, community: @church, channel: @channel)),
      "community_must_read/no actor" => note(:community_must_read, notifiable: CommunityBreath.new(id: 4614, community: @church), actor: nil),
      "community_pulse" => note(:community_pulse, notifiable: @church, actor: nil),
      "community_join_request" => note(:community_join_request, notifiable: CommunityJoinRequest.new(id: 4615, community: @church)),
      "community_join_accepted" => note(:community_join_accepted, notifiable: @church),

      # Pages
      "page_invite/admin" => note(:page_invite, notifiable: PageMembership.new(id: 4701, page: @page, role: "admin")),
      "page_invite/editor" => note(:page_invite, notifiable: PageMembership.new(id: 4702, page: @page, role: "editor")),
      "page_invite/no role" => note(:page_invite, notifiable: PageMembership.new(id: 4703, page: @page)),
      "page_new_follower/one" => note(:page_new_follower, notifiable: @page),
      "page_new_follower/several" => note(:page_new_follower, notifiable: followed_page, created_at: 1.hour.ago),
      "page_new_follower/not a page" => note(:page_new_follower, notifiable: @church),
      "page_verified" => note(:page_verified, notifiable: @page, actor: nil),
      "page_claimed" => note(:page_claimed, notifiable: @page),
      "page_claimed/no actor" => note(:page_claimed, notifiable: @page, actor: nil),
      "page_welcomed" => note(:page_welcomed, notifiable: @page, actor: nil),
      "page_mentioned" => note(:page_mentioned, notifiable: @post),
      "page_mentioned/gone" => note(:page_mentioned, notifiable: @owner),

      # Rooms and games
      "room_champion" => note(:room_champion, notifiable: RoomChampion.new(id: 4801, room: @room)),
      "room_champion/no room" => note(:room_champion, notifiable: RoomChampion.new(id: 4802)),
      "room_idea_opened" => note(:room_idea_opened, notifiable: RoomIdea.new(id: 4803, name: "Night Owls", room: @room)),
      "room_idea_opened/not yet" => note(:room_idea_opened, notifiable: RoomIdea.new(id: 4804, name: "Early Birds")),
      "quiz_duel_invite" => note(:quiz_duel_invite, notifiable: QuizDuel.new(id: 4805)),
      "fellowship_invite" => note(:fellowship_invite, notifiable: FellowshipGame.new(id: 4806)),
      "fellowship_prayed" => note(:fellowship_prayed, notifiable: FellowshipGame.new(id: 4807)),
      "friday_night_live" => note(:friday_night_live, notifiable: FridayNight.new(id: 4808, night_on: Date.new(2027, 1, 8), activity: FridayNight::ACTIVITIES.keys.first), actor: nil),
      "friday_night_live/live" => note(:friday_night_live, notifiable: FridayNight.new(id: 4809, night_on: Date.new(2027, 1, 8), activity: FridayNight::ACTIVITIES.keys.first, live_sent_at: 2.hours.ago), actor: nil, created_at: 1.hour.ago),

      # Campaigns and system
      "app_update" => note(:app_update, notifiable: AppRelease.new(id: 4901, platform: "android", latest_version: "2.4.0"), actor: nil),
      "bible_reminder" => note(:bible_reminder, notifiable: BibleHabit.new(id: 4902, user: @owner), actor: nil),
      "feedback_request" => note(:feedback_request, notifiable: FeedbackCampaign.new(id: 4903, title: "The new feed"), actor: nil),
      "live_event" => note(:live_event, notifiable: LiveEvent.new(id: 4904, slug: "te21", title: "The Experience 21"), actor: nil),
      "we_missed_you" => note(:we_missed_you, notifiable: WinBackNudge.new(id: 4905, items: [ { "text" => "3 new breaths", "path" => "/feed?x=1" } ]), actor: nil),
      "we_missed_you/blank" => note(:we_missed_you, notifiable: @owner, actor: nil),
      "christmas_countdown" => note(:christmas_countdown, notifiable: Post.new(id: 4906, slug: "xmas", title: Christmas2026.days.find { |d| d.alert.present? }.post_title), actor: nil),
      "together_day" => note(:together_day, notifiable: Post.new(id: 4907, slug: "together-3", title: Together.post_title(Together.days[2])), actor: nil),
      "together_nudge" => note(:together_nudge, notifiable: Post.new(id: 4907, slug: "together-3", title: Together.post_title(Together.days[2])), actor: nil),
      "together_day/unknown" => note(:together_day, notifiable: @post, actor: nil),

      # No type at all
      "no type" => Notification.new(notifiable: @post, user: @owner)
    }
  end

  def waiting_conversation(count)
    conversation = Conversation.new(id: 4999)
    conversation.define_singleton_method(:unread_count_for) { |_user| count }
    conversation
  end

  # A fixed id keeps the link the same run to run.
  def reacted_status(kind)
    status = Status.new(id: 4990 + Status::REACTIONS.keys.index(kind), user: @owner, body: "Pray for me", reactions_count: 1, expires_at: 1.day.from_now)
    status.save!(validate: false)
    StatusReaction.create!(status: status, user: @actor, kind: kind)
    status.reactions_count = 1 # just this one
    status
  end

  def followed_page
    page = Page.create!(name: "River Hall", handle: "nkriver", category: "church", created_by: @owner)
    page.follows.create!(user: @actor)
    2.times { |i| page.follows.create!(user: create_member("nk_follower_#{i}")) }
    page
  end

  def outcome
    yield
  rescue StandardError => e
    "raises #{e.class}"
  end

  def observe(notification)
    {
      "message" => outcome { notification.message },
      "web_message" => outcome { notification.web_message },
      "target_path" => outcome { notification.target_path },
      "web_icon" => outcome { notification.web_icon }
    }
  end

  test "every type, every branch: the same words, link and icon as before" do
    actual = cases.transform_values { |n| observe(n) }

    if ENV["RECORD_NOTIFICATION_KINDS"]
      File.write(GOLDEN, actual.to_yaml)
      skip "recorded #{actual.size} cases"
    end

    expected = YAML.load_file(GOLDEN)
    assert_equal expected.keys.sort, actual.keys.sort
    expected.each { |label, outputs| assert_equal outputs, actual[label], label }
  end

  test "every notification type has a case here" do
    covered = cases.values.filter_map(&:notification_type).uniq
    assert_empty Notification.notification_types.keys - covered, "add a case (and re-record) for each new type"
  end

  test "birthday and contact alerts with a deleted sender open the alerts page without an error" do
    member = User.create!(username: "nk_lonely", email: "nk-lonely@example.com", password: SecureRandom.base58(16))
    %w[birthday contact_shared].each do |type|
      alert = Notification.new(user: member, actor: nil, notification_type: type)
      assert_equal "/notifications", alert.kind.path, type
    end
  end
end
