# frozen_string_literal: true

require "test_helper"

# The comment list on a breath's page loads in a fixed number of queries,
# however many comments, replies, authors and reactions it has.
class PostCommentsQueriesTest < ActionDispatch::IntegrationTest
  setup do
    @stub_was = ENV["AI_MODERATION_STUB"]
    ENV["AI_MODERATION_STUB"] = "1"
    attrs = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @reader = create_member("cq_reader", **attrs)
    @people = Array.new(4) { |i| create_member("cq_person#{i}", **attrs) }
    room = Room.create!(name: "Query Room", description: "x", room_type: :general, is_public: true)
    @post = Post.create!(user: @people.first, room: room, title: "A breath", content: "Grace and peace to all of you here.",
                         status: :published, moderation_status: :approved, allow_comments: true)
  end

  teardown { ENV["AI_MODERATION_STUB"] = @stub_was }

  def add_thread(index)
    author = @people[index % @people.size]
    root = Comment.create!(post: @post, user: author, content: "Comment number #{index}")
    reply = Comment.create!(post: @post, user: @people[(index + 1) % @people.size], parent_comment: root, content: "Reply #{index}")
    # An older two-level chain: shown flat under the same thread.
    Comment.create!(post: @post, user: @people[(index + 2) % @people.size], parent_comment: reply, content: "Deeper #{index}")
    Like.create!(user: @reader, likeable: root, reaction_emoji: "🙏")
    Like.create!(user: author, likeable: reply, reaction_emoji: "❤️")
    root
  end

  def count_queries
    n = 0
    cb = ->(*, payload) { n += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(cb, "sql.active_record") { get post_path(@post) }
    assert_response :success
    n
  end

  test "the comment list costs the same number of queries for 2 threads or 12" do
    sign_in @reader
    2.times { |i| add_thread(i) }
    small = count_queries
    10.times { |i| add_thread(i + 2) }
    large = count_queries
    assert_operator large, :<=, small + 3, "queries: #{small} → #{large}"
  end

  test "replies, deeper replies and my reaction all show under the right comment" do
    sign_in @reader
    root = add_thread(0)
    get post_path(@post)
    assert_response :success

    assert_select "##{ActionView::RecordIdentifier.dom_id(root)}" do
      assert_select ".cm-thread .cm--reply", 2
      assert_select "##{ActionView::RecordIdentifier.dom_id(root, :reactions)} .fc-reaction-pill.is-mine", 1
    end
  end

  test "a held reply stays hidden from other readers" do
    root = add_thread(0)
    Comment.create!(post: @post, user: @people[1], parent_comment: root, content: "Held words", moderation_status: :pending_review)
    sign_in @reader
    get post_path(@post)
    assert_response :success
    assert_not_includes response.body, "Held words"
  end
end
