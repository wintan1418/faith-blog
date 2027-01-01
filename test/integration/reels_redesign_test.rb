# frozen_string_literal: true

require "test_helper"

# The reels redesign: For you / Following tabs, Save, Follow from the reel,
# the More sheet, and comments with likes, threaded replies and an emoji row.
class ReelsRedesignTest < ActionDispatch::IntegrationTest
  include ReelHelpers

  setup do
    @admin = create_member("rd_admin", role: :admin)
    @member = create_member("rd_member")
    @poster = create_member("rd_poster", role: :admin)
    @other = create_member("rd_other", role: :admin)
    @reel = make_reel(@poster, "Followed one")
    @stranger_reel = make_reel(@other, "Stranger one")
  end

  test "one clean header: For you and Following tabs, no Preview tag" do
    sign_in @member
    get reels_path
    assert_select ".rl-tabs .rl-tab.is-on", text: "For you"
    assert_select "[data-testid=reels-following-tab]", text: "Following"
    assert_select ".rl-bar .rl-pill", count: 0
    assert_select "[data-testid=reel-mute]", count: 1
    assert_select ".rl-sound", count: 0
  end

  test "Following shows reels only from people you follow" do
    sign_in @member
    @member.follow(@poster)
    get reels_path(tab: "following")
    assert_select ".rl-tab.is-on", text: "Following"
    assert_equal [ "Followed one" ], captions
  end

  test "Following with nobody followed says so" do
    sign_in @member
    get reels_path(tab: "following")
    assert_select "[data-testid=reels-empty]", text: /Tap Follow on a reel/
    # Watch For you leads; Back to the feed is the quieter outline button.
    assert_select "[data-testid=reels-empty] a.rl-empty-btn:not(.is-quiet)", text: "Watch For you"
    assert_select "[data-testid=reels-empty] a.rl-empty-btn.is-quiet", text: "Back to the feed"
  end

  test "guests asking for Following get For you" do
    get reels_path(tab: "following")
    assert_select ".rl-tab.is-on", text: "For you"
    assert_equal 2, captions.size
  end

  test "Follow shows on other people's reels, not your own" do
    sign_in @poster
    get reels_path
    follows = css_select("[data-testid=reel] [data-testid=reel-follow]")
    assert_equal 1, follows.size
    @poster.follow(@other)
    get reels_path
    assert_select "[data-testid=reel-follow].is-on", text: "Following"
  end

  test "saving a reel toggles" do
    sign_in @member
    post save_reel_path(@reel), as: :json
    assert_equal({ "saved" => true }, response.parsed_body)
    assert ReelSave.exists?(user: @member, reel: @reel)
    get reels_path
    assert_select "#reel_#{@reel.id} [data-testid=reel-save].is-on", text: /Saved/
    post save_reel_path(@reel), as: :json
    assert_equal({ "saved" => false }, response.parsed_body)
    assert_not ReelSave.exists?(user: @member, reel: @reel)
  end

  test "saving needs an account" do
    post save_reel_path(@reel), as: :json
    assert_response :unauthorized
  end

  test "the rail has like, comments, share, save, more and the disc; views sit under the caption" do
    get reels_path
    item = css_select("#reel_#{@reel.id}").first
    labels = item.css(".rl-actions .rl-act").map { |b| b["aria-label"] }
    assert_equal [ "Like", "Comments", "Share", "Save", "More" ], labels
    assert item.at_css(".rl-actions .rl-disc")
    assert_nil item.at_css(".rl-actions [data-testid=reel-views]")
    assert item.at_css(".rl-info [data-testid=reel-views]")
    assert item.at_css(".rl-audio")
    assert_select "[data-testid=reel-more-sheet]"
  end

  test "comments: count, emoji row, likes and replies in a thread" do
    sign_in @member
    top = @reel.comments.create!(user: @other, body: "Lovely")
    post reel_comments_path(@reel), params: { reel_comment: { body: "Agreed", parent_id: top.id } }, as: :turbo_stream
    assert_response :success
    reply = ReelComment.last
    assert_equal top.id, reply.parent_id
    assert_match "reel_replies_#{top.id}", response.body

    # A reply to a reply joins the same thread.
    post reel_comments_path(@reel), params: { reel_comment: { body: "Me too", parent_id: reply.id } }, as: :turbo_stream
    assert_equal top.id, ReelComment.last.parent_id
    assert_equal 2, top.reload.replies_count

    post like_reel_comment_path(@reel, top), as: :json
    assert_equal({ "liked" => true, "likes" => 1 }, response.parsed_body)

    get reel_comments_path(@reel)
    assert_select "[data-testid=reel-comments-count]", text: "3 comments"
    assert_select ".rl-emoji", count: 8
    assert_select "#comment_#{top.id}, #reel_comment_#{top.id}" do
      assert_select "[data-testid=reel-comment-like].is-on"
      assert_select ".rl-replies [data-testid=reel-comment]", count: 2
    end

    post like_reel_comment_path(@reel, top), as: :json
    assert_equal({ "liked" => false, "likes" => 0 }, response.parsed_body)
  end

  test "most-liked comments come first" do
    quiet = @reel.comments.create!(user: @other, body: "First but quiet")
    loved = @reel.comments.create!(user: @poster, body: "Loved")
    loved.comment_likes.create!(user: @member)
    get reel_comments_path(@reel)
    bodies = css_select("#reel_comment_list > li > .rl-comment-main .rl-comment-body").map { |p| p.text.strip }
    assert_equal [ "Loved", "First but quiet" ], bodies
    assert quiet
  end

  test "the feed shelf has a See all link and no Preview border ring" do
    sign_in @member
    Post.create!(user: @admin, room: Room.create!(name: "Rd room", slug: "rd-room", description: "x", is_public: true),
                 content: "Hello", status: :published, moderation_status: :approved, published_at: 1.minute.ago)
    get feed_path
    assert_select ".rl-shelf-all", text: /See all/
  end

  test "posting stays admin-only" do
    sign_in @member
    get reels_path
    assert_select "[data-testid=reels-new]", count: 0
    sign_in @admin
    get reels_path
    assert_select "[data-testid=reels-new]", count: 1
  end

  private

  def captions = css_select("[data-testid=reel] .rl-caption").map { |p| p.text.strip }

  def make_reel(user, caption)
    published_reel(user, caption: caption)
  end
end
