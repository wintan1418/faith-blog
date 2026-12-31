# frozen_string_literal: true

require "test_helper"

# Runs the real ffmpeg conversion on a tiny generated clip.
class ReelProcessingJobTest < ActiveJob::TestCase
  setup do
    skip "ffmpeg isn't installed" unless ReelTranscoder.ffmpeg_available?
    @admin = create_member("rpj_admin", role: :admin)
    @dir = Dir.mktmpdir("reel-test-")
  end

  teardown { FileUtils.remove_entry(@dir) if @dir }

  # A clip with a sound track and a fake GPS location in its metadata.
  def clip(seconds:, size: "360x640")
    path = File.join(@dir, "clip-#{seconds}.mp4")
    system("ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", "testsrc=size=#{size}:rate=30", "-f", "lavfi",
           "-i", "sine=frequency=440", "-t", seconds.to_s, "-metadata", "location=+51.5074-000.1278/",
           "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", path, exception: true)
    path
  end

  def reel_from(path)
    reel = @admin.reels.build(caption: "Test")
    reel.source.attach(io: File.open(path), filename: "clip.mp4", content_type: "video/mp4")
    reel.save!
    reel
  end

  test "converts the upload into a sharp file, a light file and a cover, then drops the original" do
    reel = reel_from(clip(seconds: 3, size: "1080x1920"))
    perform_enqueued_jobs { ReelProcessingJob.perform_now(reel) }
    reel.reload

    assert reel.state_ready?
    assert_equal [ 720, 1280 ], [ reel.width, reel.height ]
    assert_in_delta 3000, reel.duration_ms, 200
    assert reel.video.attached?
    assert reel.video_small.attached?
    assert reel.poster.attached?
    assert_not reel.source.attached?
    assert reel.published?

    reel.video.open do |file|
      tags = `ffprobe -v error -show_entries format_tags -of default=nw=1 #{file.path.shellescape}`
      assert_no_match(/location/i, tags, "location metadata must be stripped")
      small = reel.video_small.blob.byte_size
      assert_operator small, :<, reel.video.blob.byte_size
    end
  end

  test "a video longer than the limit is refused with a reason" do
    reel = reel_from(clip(seconds: Reel::MAX_SECONDS + 5, size: "64x112"))
    ReelProcessingJob.perform_now(reel)
    reel.reload

    assert reel.state_failed?
    assert_match(/up to #{Reel::MAX_SECONDS} seconds/, reel.failure_reason)
    assert_not reel.published?
  end
end
