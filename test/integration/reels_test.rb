# frozen_string_literal: true

require "test_helper"

class ReelsTest < ActionDispatch::IntegrationTest
  include ReelHelpers
  include ActiveJob::TestHelper

  setup do
    @admin = create_member("rl_admin", role: :admin)
    @member = create_member("rl_member")
  end

  test "guests can watch reels, and the newest come first" do
    older = published_reel(@admin, caption: "Older reel")
    newer = published_reel(@admin, caption: "Newer reel")
    older.update_columns(created_at: 1.hour.ago)

    get reels_path
    assert_response :success
    ids = css_select("[data-testid=reel]").map { |n| n["id"] }
    assert_equal [ "reel_#{newer.id}", "reel_#{older.id}" ], ids
  end

  test "videos are only fetched when a reel comes into view" do
    published_reel(@admin)
    get reels_path
    video = css_select("[data-testid=reel] video").first
    assert_nil video["src"]
    assert_equal "none", video["preload"]
  end

  test "a shared link opens the feed at that reel" do
    first = published_reel(@admin, caption: "First")
    linked = published_reel(@admin, caption: "Linked")
    linked.update_columns(created_at: 1.day.ago)

    get reel_path(linked)
    assert_response :success
    assert_equal "reel_#{linked.id}", css_select("[data-testid=reel]").first["id"]
    assert_includes response.body, "reel_#{first.id}"
  end

  test "reels still being prepared, removed or blocked never show" do
    live = published_reel(@admin, caption: "Live")
    processing = published_reel(@admin, caption: "Processing")
    processing.update_columns(state: Reel.states[:processing])
    removed = published_reel(@admin, caption: "Removed")
    removed.remove!
    blocked = published_reel(@admin, caption: "Blocked")
    blocked.update_columns(moderation_status: Reel.moderation_statuses[:blocked])

    get reels_path
    assert_equal [ "reel_#{live.id}" ], css_select("[data-testid=reel]").map { |n| n["id"] }

    get reel_path(processing)
    assert_redirected_to reels_path
  end

  test "an empty feed says reels are coming" do
    get reels_path
    assert_select "[data-testid=reels-empty]"
  end

  test "sample reels are labelled" do
    published_reel(@admin, sample: true)
    get reels_path
    assert_select ".rl-pill-sample", text: "Sample"
  end

  test "posting is in preview: members are turned away, admins can post" do
    sign_in @member
    get new_reel_path
    assert_redirected_to reels_path

    sign_in @admin
    get new_reel_path
    assert_response :success

    video = Rack::Test::UploadedFile.new(StringIO.new("fake"), "video/mp4", original_filename: "clip.mp4")
    assert_enqueued_with(job: ReelProcessingJob) do
      post reels_path, params: { reel: { caption: "My first reel", source: video } }
    end
    assert_redirected_to new_reel_path
    reel = @admin.reels.last
    assert reel.state_processing?
    assert_equal "My first reel", reel.caption
  end

  test "an upload that isn't a video is refused" do
    sign_in @admin
    photo = Rack::Test::UploadedFile.new(ReelHelpers::PHOTO, "image/jpeg")
    assert_no_difference -> { Reel.count } do
      post reels_path, params: { reel: { source: photo } }
    end
    assert_response :unprocessable_entity
  end

  test "liking toggles and needs an account" do
    reel = published_reel(@admin)
    post like_reel_path(reel), as: :json
    assert_response :unauthorized

    sign_in @member
    post like_reel_path(reel), as: :json
    assert_equal({ "liked" => true, "likes" => 1 }, response.parsed_body)
    post like_reel_path(reel), as: :json
    assert_equal({ "liked" => false, "likes" => 0 }, response.parsed_body)
  end

  test "a view counts once per session" do
    reel = published_reel(@admin)
    post view_reel_path(reel)
    assert_equal({ "counted" => true, "views" => 1 }, response.parsed_body)
    post view_reel_path(reel)
    assert_equal({ "counted" => false, "views" => 1 }, response.parsed_body)
    assert_equal 1, reel.reload.views_count
  end

  test "view counts show in the player and on the feed row, shortened" do
    reel = published_reel(@admin)
    reel.update_columns(views_count: 1234)
    get reels_path
    assert_select "[data-testid=reel][data-views='1.2K']" # shown in the More sheet
    assert_select "[data-testid=reel-views]", text: "1.2K views" # and on the reel itself
    sign_in @member
    create_post_for_shelf = Post.create!(user: @admin, room: Room.create!(name: "Shelf room", description: "x", is_public: true),
                                         content: "Hello", status: :published, moderation_status: :approved, published_at: 1.minute.ago)
    assert create_post_for_shelf.persisted?
    get feed_path
    assert_select "[data-testid=reel-shelf-views]", text: /1.2K/
  end

  test "only the author or an admin can remove a reel" do
    reel = published_reel(@admin)
    sign_in @member
    delete reel_path(reel)
    assert_response :forbidden
    assert_nil reel.reload.removed_at

    sign_in @admin
    delete reel_path(reel)
    assert reel.reload.removed_at
  end

  test "the feed shows a row of reels, each opening that person's reels" do
    published_reel(@admin)
    @admin.posts.create!(content: "Grateful today.", status: :published, published_at: Time.current)
    sign_in @member
    get feed_path
    assert_response :success
    assert_select "[data-testid=reels-shelf] a[href=?]", reels_path(from: @admin.username)
    assert_operator response.body.index("reels-shelf"), :<, response.body.index("feed_list"), "the row sits above the posts"
  end

  test "the feed has no reels row when there are no reels" do
    sign_in @member
    get feed_path
    assert_select "[data-testid=reels-shelf]", count: 0
  end
end
