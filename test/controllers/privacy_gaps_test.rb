# frozen_string_literal: true

require "test_helper"

# Privacy gaps closed together (Dec 2026):
#   1. blocking can't be used to find out who wrote an anonymous breath
#   2. blocks hold on /u/:username/posts, follower lists, people search,
#      @mention autocomplete and @everyone
#   3. editing a breath runs create's room and quote checks
#   4. a repost of a drafted / archived breath leaves the resharer's profile
#   5. breaths in private rooms stay with that room's members
class PrivacyGapsTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    flags = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @viewer  = create_member("pg_viewer", **flags)
    @suspect = create_member("pg_suspect")
    @other   = create_member("pg_other")
    @room = Room.create!(name: "PG Room", description: "x", room_type: :general, is_public: true)
  end

  def breath(user, title, **attrs)
    Post.create!({ user: user, room: @room, title: title, content: "Words of #{title}", status: :published,
                   moderation_status: :approved, allow_comments: true }.merge(attrs))
  end

  def comment_params(text = "A kind word for you all")
    { comment: { content: text } }
  end

  # ---- 1. Anonymous authors can't be unmasked by blocking ---------------

  # Everything the viewer can observe about one anonymous breath.
  def observe_anonymous(anon)
    seen = {}
    post post_comments_path(anon), params: comment_params
    seen[:comment] = [ response.status, flash.to_hash ]
    seen[:comment_saved] = anon.comments.where(user: @viewer).exists?

    get feed_new_posts_path(since: (10.minutes.ago.to_r * 1_000_000).to_i)
    seen[:pill] = Nokogiri::HTML(response.body).at_css("[data-new-posts-count]")["data-new-posts-count"]

    get feed_path
    seen[:in_feed] = response.body.include?(anon.title)

    get post_path(anon)
    seen[:show] = response.status
    seen[:author_comment_visible] = response.body.include?("Only the writer knows")

    seen[:search] = SiteSearch::Visibility.new(User.find(@viewer.id))
                                          .then { |v| Post.where(id: anon.id).where(v.posts_sql("posts")).exists? }
    seen
  end

  def anonymous_scenario(author:, blocked:)
    Post.where(anonymous: true).destroy_all
    MessageBlock.delete_all
    anon = breath(author, "Anonymous confession", anonymous: true, published_at: 5.minutes.ago)
    Comment.create!(user: author, post: anon, content: "Only the writer knows", moderation_status: :approved)
    MessageBlock.create!(blocker: @viewer, blocked: blocked)
    @viewer.update_columns(feed_seen_at: nil)
    observe_anonymous(anon).tap { anon.comments.destroy_all }
  end

  test "an anonymous breath answers exactly the same whether or not the viewer blocked its author" do
    sign_in @viewer
    by_blocked = anonymous_scenario(author: @suspect, blocked: @suspect)
    by_someone_else = anonymous_scenario(author: @other, blocked: @suspect)

    assert_equal by_someone_else, by_blocked
    # …and both are the normal answer: comment accepted, breath and the
    # masked author's comment shown, counted in the pill, found in search.
    assert by_blocked[:comment_saved]
    assert_nil by_blocked[:comment][1]["alert"]
    assert by_blocked[:in_feed]
    assert by_blocked[:author_comment_visible]
    assert_equal "1", by_blocked[:pill]
    assert by_blocked[:search]
  end

  test "the block still stops comments on a named breath" do
    post_by_suspect = breath(@suspect, "Named breath")
    MessageBlock.create!(blocker: @viewer, blocked: @suspect)
    sign_in @viewer

    post post_comments_path(post_by_suspect), params: comment_params
    assert_equal "You can't comment here.", flash[:alert]
    assert_not post_by_suspect.comments.where(user: @viewer).exists?
  end

  test "replying to the masked author's comment: no refusal, and no @mention of their real name" do
    anon = breath(@suspect, "Anon thread", anonymous: true)
    root = Comment.create!(user: @other, post: anon, content: "First comment here", moderation_status: :approved)
    authors_reply = Comment.create!(user: @suspect, post: anon, parent_comment: root, content: "Thank you all",
                                    moderation_status: :approved)
    MessageBlock.create!(blocker: @viewer, blocked: @suspect)
    sign_in @viewer

    post reply_post_comment_path(anon, authors_reply), params: comment_params("Praying for you friend")
    assert_nil flash[:alert]
    reply = anon.comments.where(user: @viewer).last
    assert reply, "the reply was saved"
    assert_no_match "pg_suspect", reply.content.to_plain_text
  end

  test "commenting on an anonymous breath earns the same seeds either way" do
    anon_by_suspect = breath(@suspect, "Anon by suspect", anonymous: true)
    anon_by_other = breath(@other, "Anon by other", anonymous: true)
    MessageBlock.create!(blocker: @viewer, blocked: @suspect)
    text = "A long enough comment to count for seeds here"
    c1 = Comment.create!(user: @viewer, post: anon_by_suspect, content: text, moderation_status: :approved)
    c2 = Comment.create!(user: @viewer, post: anon_by_other, content: text, moderation_status: :approved)

    earned = ->(c) { SeedEvent.where(user_id: @viewer.id, kind: "comment", comment_id: c.id).count }
    assert_equal earned.call(c2), earned.call(c1)
    # The blocked author still gets nothing from the blocker.
    assert_not SeedEvent.exists?(user_id: @suspect.id, kind: "comment_received", actor_id: @viewer.id)
  end

  test "a masked author's alerts aren't held back by a block (they show as Someone)" do
    anon = breath(@suspect, "Anon with mention", anonymous: true)
    MessageBlock.create!(blocker: @viewer, blocked: @suspect)
    note = Notification.create(user: @viewer, actor: @suspect, notifiable: anon, notification_type: :mentioned)
    assert note.persisted?
    assert_nil note.actor_id

    named = breath(@suspect, "Named with mention")
    refused = Notification.create(user: @viewer, actor: @suspect, notifiable: named, notification_type: :mentioned)
    assert_not refused.persisted?
  end

  # ---- 2. Blocks everywhere ----------------------------------------------

  test "a blocked member can't read the blocker's breaths at /u/:username/posts" do
    breath(@viewer, "Blocker breath")
    MessageBlock.create!(blocker: @viewer, blocked: @suspect)
    sign_in @suspect

    get posts_user_path(@viewer.username)
    assert_response :success
    assert_no_match "Blocker breath", response.body

    sign_in @other
    get posts_user_path(@viewer.username)
    assert_match "Blocker breath", response.body
  end

  test "follower lists, people search and mention autocomplete leave blocked members out" do
    @other.follow(@suspect)
    @other.follow(@viewer)
    MessageBlock.create!(blocker: @viewer, blocked: @suspect)
    sign_in @viewer

    get followers_user_path(@suspect.username)
    assert_redirected_to user_path(@suspect.username)
    get following_user_path(@other.username)
    assert_response :success
    assert_no_match "pg_suspect", response.body

    get people_path(q: "pg_")
    assert_no_match "pg_suspect", response.body
    assert_match "pg_other", response.body

    get mentions_path(query: "pg_")
    names = response.parsed_body.map { |s| s["username"] }
    assert_includes names, "pg_other"
    assert_not_includes names, "pg_suspect"
  end

  test "@everyone doesn't reach anyone blocked either way with the author" do
    [ @viewer, @suspect, @other ].each { |u| RoomMembership.create!(room: @room, user: u) }
    MessageBlock.create!(blocker: @viewer, blocked: @suspect)

    loud = breath(@suspect, "Hey @everyone")
    pinged = Notification.where(notifiable: loud, notification_type: :everyone_mention).pluck(:user_id)
    assert_includes pinged, @other.id
    assert_not_includes pinged, @viewer.id
  end

  test "@everyone from an anonymous breath reaches everyone, blocked or not, with no name" do
    [ @viewer, @suspect, @other ].each { |u| RoomMembership.create!(room: @room, user: u) }
    MessageBlock.create!(blocker: @viewer, blocked: @suspect)

    loud = breath(@suspect, "Anon hey @everyone", anonymous: true)
    notes = Notification.where(notifiable: loud, notification_type: :everyone_mention)
    assert_equal [ @other.id, @viewer.id ].sort, notes.pluck(:user_id).sort
    assert notes.all? { |n| n.actor_id.nil? }
  end

  # ---- 3. Editing runs create's checks -------------------------------------

  test "editing can't move a breath into a private room you're not in, or quote what you can't see" do
    secret = Room.create!(name: "Secret Room", description: "x", room_type: :general, is_public: false)
    hidden = breath(@other, "Draft elsewhere", status: :draft)
    mine = breath(@viewer, "My breath")
    sign_in @viewer

    patch post_path(mine), params: { post: { title: "My breath", room_id: secret.id, quoted_post_id: hidden.id } }
    mine.reload
    assert_equal @room.id, mine.room_id
    assert_nil mine.quoted_post_id

    RoomMembership.create!(room: secret, user: @viewer)
    visible = breath(@other, "Quotable")
    patch post_path(mine), params: { post: { title: "My breath", room_id: secret.id, quoted_post_id: visible.id } }
    mine.reload
    assert_equal secret.id, mine.room_id
    assert_equal visible.id, mine.quoted_post_id
  end

  # ---- 4. Reposts of unpublished breaths -----------------------------------

  test "a repost of a breath its author drafted or archived leaves the resharer's profile, signed in or out" do
    original = breath(@other, "Once public words")
    Reshare.create!(user: @suspect, post: original)

    get user_path(@suspect.username)
    assert_match "Once public words", response.body

    original.update_columns(status: Post.statuses[:draft])
    get user_path(@suspect.username)
    assert_no_match "Once public words", response.body

    sign_in @viewer
    get user_path(@suspect.username)
    assert_no_match "Once public words", response.body
  end

  # ---- 5. Private rooms ----------------------------------------------------

  test "breaths in a private room stay with its members" do
    secret = Room.create!(name: "Closed Room", description: "x", room_type: :general, is_public: false)
    RoomMembership.create!(room: secret, user: @other)
    inside = breath(@other, "Room secret words", room: secret, published_at: 5.minutes.ago)

    assert_not inside.readable_by?(nil)
    assert_not inside.visible_to?(@viewer)
    assert inside.visible_to?(@other)

    sign_in @viewer
    get feed_new_posts_path(since: (10.minutes.ago.to_r * 1_000_000).to_i)
    assert_select "[data-new-posts-count='0']"
    get feed_path
    assert_no_match "Room secret words", response.body
    get user_path(@other.username)
    assert_no_match "Room secret words", response.body
    get post_path(inside)
    assert_response :not_found
    sign_in @viewer # (the 404 page doesn't keep the test session)
    post post_comments_path(inside), params: comment_params
    assert_response :not_found
    assert_not inside.comments.exists?

    sign_in @other
    get feed_path
    assert_match "Room secret words", response.body
    get user_path(@other.username)
    assert_match "Room secret words", response.body
  end
end
