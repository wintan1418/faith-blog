# frozen_string_literal: true

require "test_helper"

# The author of an anonymous breath must stay anonymous when they reply under
# it, in the feed's inline thread as well as on the breath's own page: no
# name, no photo, no profile link, and no @handle pre-filled into a reply.
class AnonymousAuthorRepliesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @author = create_member("hidden_author", welcomed_at: Time.current, tour_completed_at: Time.current)
    @reader = create_member("curious_reader", welcomed_at: Time.current, tour_completed_at: Time.current)
    @post = Post.create!(user: @author, kind: :breath, status: :published, anonymous: true, title: "A question I can't ask by name",
                         content: "<div>Please advise.</div>")
    @first = Comment.create!(post: @post, user: @reader, content: "Have you spoken to anyone?")
    @reply = Comment.create!(post: @post, user: @author, content: "Not yet, I am afraid to.", parent_comment: @first)
    @top = Comment.create!(post: @post, user: @author, content: "Thank you all for answering.")
  end

  test "the feed's inline thread shows the author as Anonymous to everyone else" do
    sign_in @reader
    get inline_thread_post_path(@post)
    assert_response :success
    assert_select "##{dom_id(@top)} [data-testid=anonymous-author]", "Anonymous"
    assert_select "##{dom_id(@reply)} [data-testid=anonymous-author]", "Anonymous"
    assert_no_match(/hidden_author/, response.body, "the hidden author's username must not appear anywhere in the thread")
    assert_select "##{dom_id(@first)} a.fc-breath-name", "curious_reader"
  end

  test "the breath's own page hides them too" do
    sign_in @reader
    get post_path(@post)
    assert_response :success
    assert_no_match(/hidden_author/, response.body)
  end

  test "the author still sees their own name on their replies" do
    sign_in @author
    get inline_thread_post_path(@post)
    assert_select "##{dom_id(@top)} a.fc-breath-name", "hidden_author"
  end
end
