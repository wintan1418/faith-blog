# frozen_string_literal: true

require "test_helper"

# How reels travel: straight-to-storage uploads for posters, a sign-up card for
# visitors after a few reels, link previews that can play, and app links.
class ReelReachTest < ActionDispatch::IntegrationTest
  include ReelHelpers

  setup do
    @admin = create_member("rr_admin", role: :admin)
    @member = create_member("rr_member")
  end

  test "reel posters can upload a video straight to storage; members can't" do
    video = { filename: "clip.mp4", byte_size: 80.megabytes, checksum: Digest::MD5.base64digest("x"), content_type: "video/mp4" }
    sign_in @member
    post rails_direct_uploads_path, params: { blob: video }, as: :json
    assert_response :unprocessable_entity

    sign_in @admin
    post rails_direct_uploads_path, params: { blob: video }, as: :json
    assert_response :success
    post rails_direct_uploads_path, params: { blob: video.merge(byte_size: Reel::MAX_BYTES + 1) }, as: :json
    assert_response :unprocessable_entity
  end

  test "a reel posted from a direct upload is accepted" do
    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("fake"), filename: "clip.mp4", content_type: "video/mp4")
    sign_in @admin
    assert_difference -> { Reel.count }, 1 do
      post reels_path, params: { reel: { source: blob.signed_id, caption: "Direct" } }
    end
    assert_equal blob, Reel.last.source.blob
  end

  test "visitors watch a few reels, then are asked to join" do
    (ReelsController::GUEST_PREVIEW + 2).times { |i| published_reel(@admin, caption: "Reel #{i}") }
    get reels_path
    assert_select "[data-testid=reel]", ReelsController::GUEST_PREVIEW
    assert_select "[data-testid=reels-guest-gate] a[href=?]", new_user_registration_path

    sign_in @member
    get reels_path
    assert_select "[data-testid=reel]", ReelsController::GUEST_PREVIEW + 2
    assert_select "[data-testid=reels-guest-gate]", 0
  end

  test "no join card when there's nothing more to watch" do
    published_reel(@admin)
    get reels_path
    assert_select "[data-testid=reels-guest-gate]", 0
  end

  test "a shared reel's link preview carries its video" do
    reel = published_reel(@admin, caption: "Preview me")
    get reel_path(reel)
    assert_select "meta[property='og:video:type'][content='video/mp4']"
  end

  test "reel links open in the apps" do
    assert_includes WellKnownController::APP_PATHS, "/reels"
  end

  test "reels are capped; removing one frees a space" do
    reels = Array.new(Reel::CAP) { published_reel(@admin) }
    sign_in @admin
    get new_reel_path
    assert_select "[data-testid=reels-cap]", text: /#{Reel::CAP} of #{Reel::CAP}/
    assert_select "form.rl-form", 0

    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("fake"), filename: "clip.mp4", content_type: "video/mp4")
    assert_no_difference -> { Reel.count } do
      post reels_path, params: { reel: { source: blob.signed_id } }
    end
    video = { filename: "clip.mp4", byte_size: 1.megabyte, checksum: Digest::MD5.base64digest("x"), content_type: "video/mp4" }
    post rails_direct_uploads_path, params: { blob: video }, as: :json
    assert_response :unprocessable_entity

    reels.first.remove!
    assert_difference -> { Reel.count }, 1 do
      post reels_path, params: { reel: { source: blob.signed_id } }
    end
  end
end
