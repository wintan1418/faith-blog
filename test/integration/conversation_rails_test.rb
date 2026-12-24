# frozen_string_literal: true

require "test_helper"

# Conversation rails: replies hang off a line from the comment's photo, on the
# breath page and in the feed's thread, where "Continue this conversation"
# unfolds the rest in place.
class ConversationRailsTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @reader = create_member("crreader")
    @ada    = create_member("crada")
    @tim    = create_member("crtim")
    @post   = Post.create!(user: @ada, content: "Got the offer today", status: :published,
                           moderation_status: :approved, published_at: 1.hour.ago)
    @root   = Comment.create!(post: @post, user: @tim, content: "Congratulations!", moderation_status: :approved)
  end

  def replies(count)
    count.times.map do |i|
      Comment.create!(post: @post, user: i.even? ? @ada : @tim, content: "Reply #{i + 1}",
                      parent_comment: @root, moderation_status: :approved)
    end
  end

  def doc = Nokogiri::HTML(response.body)

  test "the breath page hangs replies on a rail next to the comment, not inside it" do
    replies(2)
    sign_in @reader
    get post_path(@post)
    root = doc.at_css("#comment_#{@root.id}")
    rail = root.at_css("> .convo-rail")
    assert rail, "the rail is a direct child of the comment"
    assert_nil root.at_css(".cm-row .convo-rail"), "the rail sits under the row, not inside the bubble column"
    assert_equal 2, rail.css("> .cm-thread-item").size
  end

  test "no rail for a comment without replies" do
    sign_in @reader
    get post_path(@post)
    assert_nil doc.at_css("#comment_#{@root.id} .convo-rail")
  end

  test "the feed thread shows three replies and unfolds the rest in place" do
    replies(5)
    sign_in @reader
    get inline_thread_post_path(@post)
    rail = doc.at_css("#comment_#{@root.id} > .convo-rail--inline")
    assert rail
    items = rail.css("> li.fc-inline-comment")
    assert_equal 5, items.size
    assert_equal 2, items.count { |li| li["class"].include?("hidden") }
    assert(items.select { |li| li["class"].include?("hidden") }.all? { |li| li["data-cm-thread-target"] == "older" })
    continue = rail.at_css("> li:last-child .convo-rail-continue")
    assert continue, "Continue this conversation ends the rail"
    assert_equal "click->cm-thread#expand", continue["data-action"]
    assert_includes doc.at_css("#comment_#{@root.id}")["data-controller"], "cm-thread"
  end

  test "a short chain has no Continue button" do
    replies(2)
    sign_in @reader
    get inline_thread_post_path(@post)
    assert_nil doc.at_css(".convo-rail-continue")
    assert_equal 2, doc.css(".convo-rail--inline > li.fc-inline-comment").size
  end

  test "a very long chain links to the breath page once unfolded" do
    replies(14)
    sign_in @reader
    get inline_thread_post_path(@post)
    rail = doc.at_css(".convo-rail--inline")
    assert_equal 12, rail.css("> li.fc-inline-comment").size
    more = rail.at_css("li.fc-inline-comment-more.hidden a")
    assert more
    assert_includes more.text, "2 more replies"
  end
end
