# frozen_string_literal: true

require "test_helper"

# A profile's breaths and reposts page through the whole history (not just
# the newest 120), newest first, loading only the page's cards.
class ProfileBreathsPagingTest < ActionDispatch::IntegrationTest
  setup do
    @stub_was = ENV["AI_MODERATION_STUB"]
    ENV["AI_MODERATION_STUB"] = "1"
    attrs = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @member = create_member("pp_member", **attrs)
    @friend = create_member("pp_friend", **attrs)
    @reader = create_member("pp_reader", **attrs)
    @room = Room.create!(name: "Paging Room", description: "x", room_type: :general, is_public: true)
  end

  teardown { ENV["AI_MODERATION_STUB"] = @stub_was }

  def breath(user, at, title)
    post = Post.create!(user: user, room: @room, title: title, content: "Grace and peace, #{title}.",
                        status: :published, moderation_status: :approved)
    post.update_columns(published_at: at, created_at: at)
    post
  end

  def repost(post, at)
    reshare = Reshare.create!(user: @member, post: post)
    reshare.update_columns(created_at: at)
    reshare
  end

  def card_ids
    css_select("article.fc-breath").map { |a| a["id"] }
  end

  test "breaths and reposts are merged newest first and paged 20 at a time" do
    own = Array.new(15) { |i| breath(@member, (2 * i + 1).hours.ago, "own #{i}") }
    shared = Array.new(10) { |i| repost(breath(@friend, 3.days.ago, "friend #{i}"), (2 * i + 2).hours.ago) }

    sign_in @reader
    get user_path(@member.username)
    assert_response :success
    ids = card_ids
    assert_equal 20, ids.size
    # own 0 (1h ago), then the first repost (2h ago), then own 1 (3h ago)…
    assert_equal [ own[0], shared[0].post, own[1], shared[1].post ].map { |p| "post_#{p.id}" }, ids.first(4)

    get user_path(@member.username, page: 2)
    assert_equal 5, card_ids.size
  end

  test "nothing is hidden past the newest 120" do
    oldest = breath(@member, 1.year.ago, "the very first")
    125.times { |i| breath(@member, (i + 1).hours.ago, "later #{i}") }

    sign_in @reader
    get user_path(@member.username, page: 7)
    assert_response :success
    assert_includes card_ids, "post_#{oldest.id}"
  end

  test "the page's cost doesn't grow with the size of the history" do
    sign_in @reader
    count = lambda do
      n = 0
      cb = ->(*, payload) { n += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
      ActiveSupport::Notifications.subscribed(cb, "sql.active_record") { get user_path(@member.username) }
      n
    end
    3.times { |i| breath(@member, (i + 1).hours.ago, "few #{i}") }
    small = count.call
    40.times { |i| breath(@member, (i + 5).hours.ago, "many #{i}") }
    large = count.call
    # 3 cards vs 20 cards: per-card partial lookups may add a little, but not 120 cards' worth.
    assert_operator large, :<=, small + 40, "queries: #{small} → #{large}"
  end

  test "anonymous breaths and private-room breaths stay off another reader's view" do
    secret_room = Room.create!(name: "Closed", description: "x", room_type: :general, is_public: false)
    anon = Post.create!(user: @member, room: @room, title: "anon", content: "Grace, quietly.", status: :published,
                        moderation_status: :approved, anonymous: true)
    closed = Post.create!(user: @member, room: secret_room, title: "closed", content: "Grace, privately.",
                          status: :published, moderation_status: :approved)
    open = breath(@member, 1.hour.ago, "open")

    sign_in @reader
    get user_path(@member.username)
    assert_includes card_ids, "post_#{open.id}"
    assert_not_includes card_ids, "post_#{anon.id}"
    assert_not_includes card_ids, "post_#{closed.id}"
  end
end
