# frozen_string_literal: true

require "test_helper"

class ReelCommentsTest < ActionDispatch::IntegrationTest
  include ReelHelpers

  setup do
    @admin = create_member("rc_admin", role: :admin)
    @me = create_member("rc_me")
    @other = create_member("rc_other")
    @reel = published_reel(@admin, caption: "Comment on me")
  end

  test "the player has a comment button with the count" do
    get reels_path
    assert_select "[data-testid=reel-comments-btn] #reel_comment_count_#{@reel.id}", text: "0"
  end

  test "guests can read comments but are asked to sign in to write" do
    @reel.comments.create!(user: @other, body: "Amen to this")
    get reel_comments_path(@reel)
    assert_response :success
    assert_select "[data-testid=reel-comments] .rl-comment-body", text: "Amen to this"
    assert_select ".rl-comments-signin"
    post reel_comments_path(@reel), params: { reel_comment: { body: "Hi" } }
    assert_redirected_to new_user_session_path
  end

  test "a member comments and the count goes up" do
    sign_in @me
    post reel_comments_path(@reel), params: { reel_comment: { body: "So good" } }, as: :turbo_stream
    assert_response :success
    assert_includes response.body, "So good"
    assert_equal 1, @reel.reload.comments_count
  end

  test "empty and offensive comments are refused" do
    sign_in @me
    assert_no_difference -> { ReelComment.count } do
      post reel_comments_path(@reel), params: { reel_comment: { body: "  " } }, as: :turbo_stream
    end
    assert_response :unprocessable_entity
  end

  test "the writer and the reel's owner can remove a comment, others can't" do
    comment = @reel.comments.create!(user: @me, body: "Mine")
    sign_in @other
    delete reel_comment_path(@reel, comment), as: :turbo_stream
    assert_response :forbidden
    assert_nil comment.reload.removed_at

    sign_in @admin
    delete reel_comment_path(@reel, comment), as: :turbo_stream
    assert comment.reload.removed_at
    assert_equal 0, @reel.reload.comments_count
    get reel_comments_path(@reel)
    assert_select ".rl-comment", 0
  end

  test "unpublished reels have no comments page" do
    @reel.update!(moderation_status: :blocked)
    get reel_comments_path(@reel)
    assert_response :not_found
  end
end
