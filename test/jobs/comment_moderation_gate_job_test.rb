# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Comments are publish-first: the request never waits on the AI. The gate job
# classifies afterwards and hides only what must come down.
class CommentModerationGateJobTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SCAM = "Double your money with my forex plan, just send me money now"

  setup do
    @stub_was = ENV["AI_MODERATION_STUB"]
    ENV["AI_MODERATION_STUB"] = "1"
    @author = create_member("cgate_author", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    @me = create_member("cgate_me", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    room = Room.create!(name: "Gate Room", description: "x", room_type: :general, is_public: true)
    @post = Post.create!(user: @author, room: room, title: "A breath", content: "Grace and peace to all of you here.",
                         status: :published, moderation_status: :approved, allow_comments: true)
  end

  teardown { ENV["AI_MODERATION_STUB"] = @stub_was }

  test "creating a comment makes no AI call in the request and queues the gate" do
    sign_in @me
    called = false
    Ai::Moderation::CommentGatekeeper.stub(:call, ->(**) { called = true }) do
      assert_enqueued_with(job: CommentModerationGateJob) do
        post post_comments_path(@post), params: { comment: { content: SCAM } }
      end
    end
    assert_not called, "the request waited on the AI"
    comment = Comment.order(:id).last
    assert comment.moderation_approved?, "comment should be live straight away"
    assert Notification.exists?(notifiable: comment, notification_type: :new_comment)
  end

  test "a reply is also published first and gated in the background" do
    parent = Comment.create!(post: @post, user: @author, content: "Welcome, friends")
    sign_in @me
    assert_enqueued_with(job: CommentModerationGateJob) do
      post reply_post_comment_path(@post, parent), params: { comment: { content: "Amen to that" } }
    end
    assert Comment.order(:id).last.moderation_approved?
  end

  test "a scam comment is hidden, its alerts withdrawn, and the author told" do
    sign_in @me
    post post_comments_path(@post), params: { comment: { content: SCAM } }
    assert Notification.exists?(notifiable: Comment.order(:id).last, user: @author)
    perform_enqueued_jobs(only: CommentModerationGateJob)
    comment = Comment.order(:id).last
    assert comment.moderation_blocked?
    assert_not Notification.exists?(notifiable: comment, user: @author), "post author still pointed at a hidden comment"
    assert Notification.exists?(notifiable: comment, user: @me, notification_type: :content_removed)
    assert_not comment.visible_to?(@author)
    assert comment.ai_moderation_review.present?
  end

  test "a clean comment stays live with a cleared review" do
    sign_in @me
    post post_comments_path(@post), params: { comment: { content: "Praying with you, brother." } }
    perform_enqueued_jobs(only: CommentModerationGateJob)
    comment = Comment.order(:id).last
    assert comment.moderation_approved?
    assert comment.ai_moderation_review.cleared?
    assert Notification.exists?(notifiable: comment, notification_type: :new_comment)
  end

  test "an AI outage leaves the comment live (fail open)" do
    comment = Comment.create!(post: @post, user: @me, content: "Fine words")
    Ai::Moderation::Reviewer.stub(:call, ->(**) { raise Ai::Moderation::Client::ApiError, "down" }) do
      CommentModerationGateJob.perform_now(comment.id)
    end
    assert comment.reload.moderation_approved?
  end

  test "the first look runs once; a reviewed comment is not re-classified" do
    comment = Comment.create!(post: @post, user: @me, content: "Fine words")
    CommentModerationGateJob.perform_now(comment.id)
    Ai::Moderation::CommentGatekeeper.stub(:call, ->(**) { flunk "classified twice" }) do
      CommentModerationGateJob.perform_now(comment.id)
    end
    assert comment.reload.moderation_approved?
  end

  test "an edit recheck never releases a hidden comment" do
    comment = Comment.create!(post: @post, user: @me, content: "Fine words", moderation_status: :blocked)
    CommentModerationGateJob.perform_now(comment.id, recheck: true)
    assert comment.reload.moderation_blocked?
  end

  test "the cheap word filter still refuses in the request" do
    sign_in @me
    assert_no_difference -> { Comment.count } do
      post post_comments_path(@post), params: { comment: { content: "you are a #{'sh' + 'it'}" } }
    end
  end
end
