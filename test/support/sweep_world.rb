# frozen_string_literal: true

# A small but complete world for the crash sweeps: one of every record a page
# can be about (posts of each kind, a room, a community, a chat with files, a
# resource, admin records, notifications of many kinds), owned by a normal
# member, with a second member and a super admin around them.
module SweepWorld
  PNG = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")

  def png_upload(name = "pixel.png")
    Rack::Test::UploadedFile.new(StringIO.new(PNG), "image/png", true, original_filename: name)
  end

  def png_blob(name = "pixel.png")
    { io: StringIO.new(PNG), filename: name, content_type: "image/png" }
  end

  def settled(username, **attrs)
    create_member(username, welcomed_at: Time.current, tour_completed_at: Time.current,
                            onboarding_dismissed_at: Time.current, **attrs)
  end

  def build_sweep_world
    @member = settled("sweep_member")
    @other = settled("sweep_other")
    @admin = settled("sweep_admin", role: :super_admin)
    [ @member, @other ].each do |u|
      u.brethren_card.update!(church_or_assembly: "Grace Assembly", bio: "A short profile for testing.",
                              occupation: "Builder", whatsapp_number: "+2348012345678", email: u.email)
    end
    ConnectionRequest.create!(sender: @member, receiver: @other, status: :pending)
    ConnectionRequest.find_by(sender: @member, receiver: @other).update!(status: :accepted)
    Follow.create!(follower: @other, following: @member)
    Follow.create!(follower: @member, following: @other)

    @room = Room.create!(name: "Sweep Room", description: "A room for the sweep", room_type: :general, is_public: true)
    RoomMembership.create!(user: @member, room: @room)

    @post = Post.create!(user: @member, room: @room, title: "", content: "Grace and peace to you @sweep_other #hope",
                         status: :published, moderation_status: :approved, allow_comments: true)
    @post.images.attach(png_blob)
    @series = @member.series.create!(title: "Sweep Series")
    @post.update!(series: @series)
    @thread = Post.create!(user: @member, room: @room, kind: :thread, title: "A thread for sweeping",
                           content: "Let us talk about grace together.", status: :published,
                           moderation_status: :approved, allow_comments: true)
    @prayer = Post.create!(user: @other, room: @room, content: "Please pray for my family this week.",
                           status: :published, moderation_status: :approved, prayer_status: :prayer_pending,
                           allow_comments: true)
    @anon = Post.create!(user: @member, content: "An anonymous breath of thanks.", anonymous: true,
                         status: :published, moderation_status: :approved, allow_comments: true)
    @draft = Post.create!(user: @member, content: "Still writing this one.", status: :draft)
    @scheduled = Post.create!(user: @member, content: "Coming soon to the feed.", status: :scheduled,
                              scheduled_for: 2.days.from_now)
    @held = Post.create!(user: @member, content: "Held for review breath.", status: :published,
                         moderation_status: :pending_review)
    @quote = Post.create!(user: @other, content: "Quoting this, amen.", quoted_post: @post, status: :published,
                          moderation_status: :approved)

    @comment = Comment.create!(user: @other, post: @post, content: "Amen to this @sweep_member")
    @reply = Comment.create!(user: @member, post: @post, parent_comment: @comment, content: "Thank you!")
    Like.create!(user: @other, likeable: @post, reaction_type: :amen)
    Like.create!(user: @member, likeable: @comment, reaction_type: :love)
    Reshare.create!(user: @other, post: @post)
    Bookmark.create!(user: @member, post: @prayer)
    PrayerIntercession.create!(user: @member, post: @prayer)
    @prayer.update!(prayer_status: :prayer_answered)

    @community = Community.create!(name: "Sweep Community", owner: @member)
    @live_event = LiveEvent.create!(title: "Sweep Live", slug: "sweep-live", starts_at: 10.minutes.ago, ends_at: 2.hours.from_now)
    @live_update = @live_event.live_updates.create!(user: @other, body: "Sweep moment")
    @community.community_memberships.find_or_create_by!(user: @member) { |m| m.role = :owner }
    @community.community_memberships.find_or_create_by!(user: @other)
    @community_breath = CommunityBreath.create!(community: @community, user: @other, body: "Peace be with this community.")
    @community_prayer = CommunityPrayer.create!(community: @community, user: @other, title: "Pray for rain")
    @friday_night = FridayNight.for(FridayNight.next_fridays(1).first)
    @outreach_invite = OutreachInvite.create!(organisation_name: "Sweep Org", email: "sweep-outreach@example.com", subject: "Hello",
                                              body: "Hi {{invite_link}}", sent_by: @admin)
    @community_prayer.mark_answered!(by: @other)
    Follow.find_or_create_by!(follower: @member, following: @other)
    @status = Status.create!(user: @other, kind: :text, body: "A sweep status", background: "mint", audience: :followers)
    @reel = Object.new.extend(ReelHelpers).published_reel(@other, caption: "A sweep reel")

    @conversation = Conversation.find_or_create_between!(@member, @other)
    @message = Message.create!(conversation: @conversation, sender: @other, body: "Hello brother!")
    @scheduled_message = @conversation.scheduled_messages.create!(sender: @member, body: "Good morning", send_at: 1.day.from_now)
    @file_message = Message.new(conversation: @conversation, sender: @member, body: "A photo")
    @file_message.images.attach(png_blob)
    @file_message.save!
    @file_attachment = @file_message.images.attachments.first

    @category = ResourceCategory.create!(name: "Sweep Category")
    @resource = Resource.create!(title: "Sweep Resource", description: "Useful", url: "https://example.com/r",
                                 resource_type: :link, user: @member, resource_category: @category)

    @experience = @member.experiences.create!(title: "Builder", organization: "Grace Co", start_on: 2.years.ago.to_date)
    @education = @member.educations.create!(school: "Grace School")
    @certification = @member.certifications.create!(name: "First Aid")
    @portfolio_item = @member.portfolio_items.create!(title: "A good work")
    @member.profile.update!(skills_list: "Carpentry, Teaching", headline: "Builder")
    SkillEndorsement.create!(user: @member, endorser: @other, skill: "Carpentry")

    @report = Report.create!(reporter: @other, reportable: @post, reason: "This looks like spam to me.")
    @review = AiModerationReview.create!(reviewable: @held, user: @member, severity: "medium",
                                         recommended_action: Ai::Moderation::Policy::ACTIONS.first)
    @mod_log = ModerationLog.create!(moderator: @admin, target: @post, action: "hold")
    @bible_verse = BibleVerse.create!(text: "Jesus wept.", reference: "John 11:35")
    @golden_breath = GoldenBreath.create!(text: "Grace upon grace.")
    @testimonial = Testimonial.create!(user: @other, body: "A calm, kind place to talk about faith and work.")
    @feedback_campaign = FeedbackCampaign.create!(title: "How is Brethreign working for you?", created_by: @admin)
    @feedback_campaign.launch!
    @celebration = Celebration.create!(name: "Christmas", greeting_title: "Merry Christmas", starts_at: 1.hour.ago,
                                       ends_at: 1.day.from_now, status: :live)
    @broadcast = Broadcast.create!(subject: "Hello all", sender: @admin, body: "<p>Grace and peace to every member this week.</p>")
    @office_conversation = OfficeConversation.create!(user: @admin, title: "Planning")
    @office_card = @office_conversation.messages.create!(role: 1, content: "Here is a draft",
                                                         payload: { "card" => { "kind" => "breath", "title" => "Draft", "body" => "A drafted breath for review." } })
    @figure = ChurchHistoryFigure.first || ChurchHistoryFigure.create!(name: "Augustine", slug: "augustine", era: ChurchHistoryFigure.eras.keys.first)

    # A page run by the member (the other member invited to its team), with a
    # post written as it, a follower and its alerts.
    @org_page = Page.create!(name: "Sweep Chapel", handle: "sweepchapel", category: "church", created_by: @member)
    @org_page.memberships.create!(user: @member, role: :owner, status: :active)
    @page_invite = @org_page.memberships.create!(user: @other, role: :editor, status: :pending, invited_by: @member)
    @page_post = Post.create!(user: @member, page: @org_page, content: "News from the chapel.", status: :published,
                              moderation_status: :approved)
    PageFollow.create!(page: @org_page, user: @admin)
    # A page Brethreign prepared for its leader (hidden until claimed), with a
    # waiting draft and its claim link.
    prep = PagePreparation.new(prepared_by: @admin, leader_name: "Sweep Leader",
                               page_attrs: { name: "Sweep Ministry", handle: "sweepministry", category: "ministry" },
                               drafts: [ { text: "A first post waiting for its leader." } ])
    prep.save || raise(prep.page.errors.full_messages.to_sentence)
    @prepared_page = prep.page
    @page_claim = prep.claim
    @prepared_draft = @prepared_page.waiting_drafts.first
    Notification.create!(user: @other, actor: @member, notifiable: @page_invite, notification_type: :page_invite)
    Notification.create!(user: @member, notifiable: @org_page, notification_type: :page_verified)
    Notification.create!(user: @member, actor: @other, notifiable: @member, notification_type: :birthday)
    Notification.create!(user: @member, notifiable: @member.profile, notification_type: :content_removed)
    Notification.create!(user: @member, notifiable: @portfolio_item, notification_type: :content_removed)
    Notification.create!(user: @member, notifiable: @held, notification_type: :post_held_for_review)
    Notification.create!(user: @member, notifiable: @held, notification_type: :post_blocked)
    Notification.create!(user: @member, notifiable: @post, notification_type: :post_featured)
    Notification.create!(user: @member, notifiable: @resource, notification_type: :resource_approved)
    @notification = @member.notifications.order(:id).first
  end

  # The value for a route's path parameter ("posts", "id"), or nil if unknown.
  def sweep_param_for(controller, name)
    case [ controller, name ]
    in [ "communities", "code" ] then @community.invite_code
    in [ "admin/outreach_invites", "id" ] then @outreach_invite.id
    in [ "admin/friday_nights", "id" ] then @friday_night.id
    in [ "admin/toons", "id" ] then @post.id
    in [ "statuses" | "admin/statuses", "id" ] then @status.id
    in [ "reels", "id" ] | [ "reel_comments", "reel_id" ] then @reel.id
    in [ "admin/ambassador_applications", "id" ]
      (AmbassadorApplication.first || AmbassadorApplication.create!(name: "Sweep", email: "sweep@example.com", country: "GH", reach: %w[schools])).id
    in [ "reel_comments", "id" ] then (@reel.comments.first || @reel.comments.create!(user: @other, body: "A sweep comment")).id
    in [ "status_shares", "type" ] then "Post"
    in [ "statuses", "username" ] then @other.username
    in [ "close_friends" | "status_mutes", "user_id" ] then @other.id
    in [ "outreach_starts" | "outreach_opt_outs", "token" ] then @outreach_invite.token
    in [ "year_one_shares", "token" ] then Wrapped.share_token(@other) || "sweep"
    in [ "greetings", "id" ] then @member.notifications.birthday.first&.id || 0
    in [ "communities", "slug" ] then @community.slug
    in [ "brethren_packs", "slug" ] then (BrethrenPack.first || BrethrenPack.create!(user: @other, title: "Sweep pack")).slug
    in [ "communities", "user_id" ] then @other.id
    in [ "community_breaths", "community_slug" ] then @community.slug
    in [ "community_breaths", "id" ] then @community_breath.id
    in [ "community_events", "community_slug" ] then @community.slug
    in [ "community_events", "id" ] then (@community.events.first || @community.events.create!(user: @community.owner, title: "Sweep", starts_at: 1.day.from_now)).id
    in [ "community_events", "slot_id" ]
      event = @community.events.first || @community.events.create!(user: @community.owner, title: "Sweep", starts_at: 1.day.from_now)
      (event.slots.first || event.slots.create!(label: "Sweep")).id
    in [ "communities", "group_slug" ]
      (@community.groups.first || Community.create!(name: "Sweep group", kind: :group, owner: @community.owner, parent: @community)).slug
    in [ "communities", "request_id" ] then @community.join_requests.find_or_create_by!(user: @other).id
    in [ "community_pages", "slug" ] then @community.slug
    in [ "community_invites" | "community_channels" | "community_checkins" | "community_asks", "community_slug" ] then @community.slug
    in [ "community_channels", "id" ] then @community.channels.find_or_create_by!(name: "Sweep").slug
    in [ "community_checkins", "id" ]
      @community.checkins.find_or_create_by!(user: @community.owner, week_on: CommunityCheckin.this_week) { |c| c.goal = "Sweep" }.id
    in [ "community_asks", "id" ] then (@community.asks.first || @community.asks.create!(user: @community.owner, title: "Sweep")).id
    in [ "live_events", "slug" ] then @live_event.slug
    in [ "admin/live_events", "id" ] then @live_event.slug
    in [ "admin/live_events", "update_id" ] then @live_update.id
    in [ "rooms/posts", "room_id" ] then @room.to_param
    in [ "rooms", "id" ] then @room.to_param
    in [ "rooms/champions", "room_id" ] then @room.to_param
    in [ "rooms/champions", "id" ]
      @room.room_memberships.find_or_create_by!(user: @member) # the sweep may have left the Room
      RoomChampion.find_or_create_by!(room: @room, user: @member, month: RoomChampion.this_month) { |c| c.chosen_by = @member }.id
    in [ "quiz_duels", "id" ] then (QuizDuel.first || QuizDuel.create!(host: @member)).id
    in [ "fellowship_games", "id" ] then (FellowshipGame.first || FellowshipGame.create!(host: @member, theme: "abiding")).id
    in [ "room_ideas", "id" ] then (RoomIdea.open.first || RoomIdea.create!(user: @member, name: "Sweep idea #{RoomIdea.count}")).id
    in [ "rooms/lives", "room_id" ] then @room.to_param
    in [ "posts", "id" ] | [ "api/v1/posts", "id" ] then @post.to_param
    in [ "series", "slug" ] | [ "series_parts" | "series_follows", "series_slug" ] then @series.slug
    in [ "series_parts", "id" ] then @post.to_param
    in [ "share_cards" | "share_trailers" | "post_og_images", "id" ] then @post.to_param
    in [ "post_og_images", "format" ] then "jpg"
    in [ "short_links", "code" ] then @post.id.to_s(36)
    in [ "short_links", "ref" ] then @member.username
    in [ "cards" | "users" | "brethren_cards" | "joins", "username" ] then @member.username
    in [ "portfolio_items", "username" ] then @member.username
    in [ "portfolio_items", "id" ] then @portfolio_item.id
    in [ "resource_items", "id" ] then @resource.to_param
    in [ "resource_categories", "id" ] then @category.to_param
    in [ "scripture_pages", "slug" ] then "john-3-16"
    in [ "index_now_keys", "indexnow_key" ] then "#{IndexNow.key}.txt"
    in [ "sitemaps", "page" ] then "1"
    in [ "church_history", "slug" ] then @figure.slug
    in [ "church_history", "era" ] then ChurchHistoryFigure.eras.keys.first
    in [ "reading_plans", "slug" ] then ReadingPlan.all.first&.slug || "none"
    in [ "pathways", "slug" ] then Pathways.slugs.first
    in [ "pathways", "number" ] then 1
    in [ "remote_work", "slug" ] then RemoteWork.edition.guides.first.slug
    in [ "remote_work", "edition" ] then RemoteWork.country_keys.first
    in [ "notifications", "id" ] then @notification.id
    in [ "contact_shares", "id" ] then 0
    in [ "bot_items", "id" ] then 0 # no pick: a 404, which must not crash
    in [ "admin/app_waitlist_entries", "platform" ] then "android"
    in [ "app_waitlist_entries", "token" ] then AppWaitlistEntry.find_or_create_by!(email: "sweep@example.com") { |e| e.platform = "ios" }.leave_token
    in [ "blog", "slug" ] then BlogArticle.all.first&.slug || "none"
    in [ "settings/experiences", "id" ] then @experience.id
    in [ "settings/educations", "id" ] then @education.id
    in [ "settings/certifications", "id" ] then @certification.id
    in [ "settings/portfolio_items", "id" ] then @portfolio_item.id
    in [ "conversations", "id" ] then @conversation.id
    in [ "messages", "conversation_id" ] then @conversation.id
    in [ "messages", "id" ] then @message.id
    in [ "scheduled_messages", "conversation_id" ] then @conversation.id
    in [ "scheduled_messages", "id" ] then @scheduled_message.id
    in [ "message_files", "conversation_id" ] then @conversation.id
    in [ "message_files", "message_id" ] then @file_message.id
    in [ "message_files", "id" ] then @file_attachment.id
    in [ "message_files", "filename" ] then "pixel.png"
    in [ "org_pages" | "page_follows" | "page_memberships" | "page_og_images" | "admin/pages", "handle" ] then @org_page.handle
    in [ "page_og_images", "format" ] then "jpg"
    in [ "page_memberships", "id" ] then @page_invite.id
    in [ "page_claims", "token" ] then @page_claim.token
    in [ "admin/prepared_pages" | "page_drafts", "handle" ] then @prepared_page.handle
    in [ "page_drafts", "id" ] then @prepared_draft.slug
    in [ "admin/users", "id" ] then @member.id
    in [ "admin/rooms", "id" ] then @room.to_param
    in [ "admin/posts", "id" ] then @post.to_param
    in [ "admin/resources", "id" ] then @resource.to_param
    in [ "admin/reports", "id" ] then @report.id
    in [ "admin/moderation_logs", "id" ] then @mod_log.id
    in [ "admin/bible_verses", "id" ] then @bible_verse.id
    in [ "admin/golden_breaths", "id" ] then @golden_breath.id
    in [ "admin/moderation_reviews", "id" ] then @review.id
    in [ "admin/broadcasts", "id" ] then @broadcast.id
    in [ "admin/feedback_campaigns" | "feedback", "id" ] then @feedback_campaign.id
    in [ "admin/celebrations", "id" ] then @celebration.id
    in [ "admin/testimonials", "id" ] then @testimonial.id
    in [ "admin/office/conversations", "id" ] then @office_conversation.id
    in [ "admin/office/cards", "id" ] then @office_card.id
    in [ "email_unsubscribes", "token" ] then "not-a-real-token"
    in [ "email_verifications", "token" ] then "not-a-real-verification-token"
    in [ "secure_accounts", "token" ] then "not-a-real-token"
    else nil
    end
  end
end
