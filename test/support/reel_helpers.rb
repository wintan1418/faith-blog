# frozen_string_literal: true

# Reels for tests without running ffmpeg: a published reel with stand-in files.
module ReelHelpers
  PHOTO = Rails.root.join("test/fixtures/files/status-photo.jpg")

  def published_reel(user, caption: "A test reel", **attrs)
    reel = user.reels.build(caption: caption, **attrs)
    reel.source.attach(io: StringIO.new("not really a video"), filename: "clip.mp4", content_type: "video/mp4")
    reel.save!
    reel.video.attach(io: StringIO.new("hd"), filename: "reel.mp4", content_type: "video/mp4", identify: false)
    reel.video_small.attach(io: StringIO.new("sd"), filename: "reel-sd.mp4", content_type: "video/mp4", identify: false)
    reel.poster.attach(io: File.open(PHOTO), filename: "reel.jpg", content_type: "image/jpeg")
    reel.update_columns(state: Reel.states[:ready], duration_ms: 65_000, width: 720, height: 1280)
    reel
  end
end
