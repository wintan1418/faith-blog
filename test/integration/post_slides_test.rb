# frozen_string_literal: true

require "test_helper"

# A post with several pictures shows them all on its page as slides to swipe
# through; a post with one picture keeps the single hero picture.
class PostSlidesTest < ActionDispatch::IntegrationTest
  PICTURE = Rails.public_path.join("share/remote-work/overview-portrait.png")

  setup { @author = create_member("slide_author", welcomed_at: Time.current, tour_completed_at: Time.current) }

  test "several pictures become slides, each numbered" do
    post = post_with(3)
    get post_path(post)
    assert_response :success
    assert_select "[data-testid=post-slides][data-controller=lightbox] .psl-slide", 3
    assert_select ".psl-count", text: "3 / 3"
    assert_select "figure.post-hero", 0
  end

  test "one picture stays a single hero picture" do
    post = post_with(1)
    get post_path(post)
    assert_response :success
    assert_select "figure.post-hero img", 1
    assert_select "[data-testid=post-slides]", 0
  end

  private

  def post_with(count)
    post = Post.create!(user: @author, kind: :breath, status: :published, title: "Pictures", content: "<div>Look.</div>")
    count.times { |i| post.images.attach(io: PICTURE.open("rb"), filename: "picture-#{i}.png", content_type: "image/png") }
    post
  end
end
