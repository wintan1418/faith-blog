# frozen_string_literal: true

require "test_helper"

# "Write a trailer" (ShareTrailersController): two tries per breath for a
# member, none spent by reopening, unlimited for super admins, and the link
# and "Come and see." added after the trailer.
class ShareTrailersTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @author = create_member("trailer_author")
    @member = create_member("trailer_member")
    @post = Post.create!(user: @author, title: "Is Jesus Compulsory? (2)",
                         content: "Every religion is a ladder. This one is a descent. God came down.",
                         status: :published, moderation_status: :approved, published_at: 1.hour.ago)
  end

  test "signed-out visitors can't write one" do
    post post_trailer_path(@post), as: :json
    assert_includes [ 302, 401 ], response.status
    assert_equal 0, ShareTrailer.count
  end

  test "a member gets two tries, then keeps the last trailer" do
    sign_in @member
    get post_trailer_path(@post)
    assert_nil response.parsed_body["text"]
    assert_equal 2, response.parsed_body["tries_left"]

    post post_trailer_path(@post)
    assert_response :success
    data = response.parsed_body
    assert_equal 1, data["tries_left"]
    assert_includes data["trailer"], "Every religion is a ladder."
    assert data["text"].end_with?("\n\nCome and see."), data["text"]
    assert_includes data["text"], "ref=#{ShareReferral.ref_for(@member, @post)}"

    get post_trailer_path(@post)
    assert_equal data["text"], response.parsed_body["text"]
    assert_equal 1, response.parsed_body["tries_left"], "reopening spends no try"

    post post_trailer_path(@post)
    assert_equal 0, response.parsed_body["tries_left"]

    post post_trailer_path(@post)
    assert_response :unprocessable_entity
    assert_match "both tries", response.parsed_body["error"]
    assert response.parsed_body["text"].present?
    assert_equal 2, ShareTrailer.where(user: @member).count
  end

  test "tries are counted per breath" do
    other = Post.create!(user: @author, title: "Another", content: "A second breath.", status: :published,
                         moderation_status: :approved, published_at: 1.hour.ago)
    2.times { ShareTrailer.create!(user: @member, post: @post, body: "x") }
    sign_in @member
    post post_trailer_path(other)
    assert_response :success
    assert_equal 1, response.parsed_body["tries_left"]
  end

  test "a super admin has no limit" do
    admin = create_member("trailer_admin")
    admin.update_columns(role: User.roles[:super_admin])
    sign_in admin
    3.times { post post_trailer_path(@post) }
    assert_response :success
    assert_nil response.parsed_body["tries_left"]
    assert_equal 3, ShareTrailer.where(user: admin).count
  end

  test "a breath the member can't see can't be trailed" do
    @post.update_columns(status: Post.statuses[:draft])
    sign_in @member
    post post_trailer_path(@post)
    assert_response :not_found
  end

  test "the share menu offers it to members" do
    sign_in @member
    get post_path(@post)
    assert_select "[data-testid=share-trailer]"
  end

  test "the writer cleans what the model returns" do
    writer = Ai::Share::TrailerWriter.new(@post)
    cleaned = writer.send(:clean, "\"Every ladder ends — keep climbing.\nRead it https://x.y/z\nCome and see.\"")
    assert_equal "Every ladder ends, keep climbing.\nRead it", cleaned
  end
end
