# frozen_string_literal: true

require "open3"

# Turns an uploaded phone video into what /reels plays, with ffmpeg:
#   hd.mp4     up to 720x1280, H.264 + AAC, about 2 Mbit/s: sharp on any phone
#   sd.mp4     up to 480x854, about 0.8 Mbit/s: for slow connections and data saver
#   poster.jpg the cover shown before the video starts
#   check.jpg  three frames side by side, for the AI moderation look
# Both MP4s start playing before they finish downloading (faststart), and all
# metadata (GPS location, camera, dates) is stripped.
class ReelTranscoder
  class Failed < StandardError; end

  TIMEOUT = 600 # seconds for any one ffmpeg run
  RENDITIONS = {
    hd: { box: [ 720, 1280 ], crf: 23, maxrate: "2500k", audio: "128k" },
    sd: { box: [ 480, 854 ], crf: 27, maxrate: "900k", audio: "96k" }
  }.freeze

  Result = Data.define(:hd, :sd, :poster, :check, :duration_ms, :width, :height)

  def self.ffmpeg_available?
    system("ffmpeg", "-version", out: File::NULL, err: File::NULL)
  end

  def initialize(input_path, dir:)
    @input = input_path.to_s
    @dir = dir.to_s
  end

  def call
    info = probe
    raise Failed, "That file has no video in it." unless info[:width]
    raise Failed, "Reels can be up to #{Reel::MAX_SECONDS} seconds long." if info[:duration] > Reel::MAX_SECONDS + 2
    raise Failed, "That video is too short." if info[:duration] < 1

    paths = RENDITIONS.to_h { |name, spec| [ name, encode(name, spec) ] }
    Result.new(hd: paths[:hd], sd: paths[:sd], poster: poster(info[:duration]), check: check_frames(info[:duration]),
               duration_ms: (info[:duration] * 1000).round, **dimensions(paths[:hd]))
  end

  private

  def probe
    out = run!("ffprobe", "-v", "error", "-print_format", "json", "-show_format", "-show_streams", @input)
    data = JSON.parse(out)
    video = Array(data["streams"]).find { |s| s["codec_type"] == "video" }
    { duration: data.dig("format", "duration").to_f, width: video&.dig("width") }
  rescue JSON::ParserError
    raise Failed, "That file couldn't be read as a video."
  end

  def encode(name, spec)
    w, h = spec[:box]
    out = File.join(@dir, "#{name}.mp4")
    run!("ffmpeg", "-y", "-v", "error", "-i", @input, "-map", "0:v:0", "-map", "0:a:0?", "-map_metadata", "-1",
         "-vf", "scale=w=#{w}:h=#{h}:force_original_aspect_ratio=decrease:force_divisible_by=2", "-fpsmax", "30",
         "-c:v", "libx264", "-preset", "faster", "-crf", spec[:crf].to_s, "-maxrate", spec[:maxrate],
         "-bufsize", "#{spec[:maxrate].to_i * 2}k", "-profile:v", "high", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", spec[:audio], "-ac", "2", "-movflags", "+faststart", "-threads", "4",
         "-t", (Reel::MAX_SECONDS + 2).to_s, out)
    out
  end

  def poster(duration)
    out = File.join(@dir, "poster.jpg")
    run!("ffmpeg", "-y", "-v", "error", "-ss", [ duration / 3.0, 1.0 ].min.round(2).to_s, "-i", @input, "-frames:v", "1",
         "-vf", "scale=w=720:h=1280:force_original_aspect_ratio=decrease", "-q:v", "4", out)
    out
  end

  def check_frames(duration)
    out = File.join(@dir, "check.jpg")
    step = duration / 4.0
    run!("ffmpeg", "-y", "-v", "error", "-i", @input,
         "-vf", "fps=1/#{step.round(3)},scale=w=360:h=640:force_original_aspect_ratio=decrease,tile=3x1",
         "-frames:v", "1", "-q:v", "5", out)
    out
  end

  def dimensions(path)
    out = run!("ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
               "-of", "csv=p=0", path)
    width, height = out.strip.split(",").map(&:to_i)
    { width: width, height: height }
  end

  def run!(*command)
    # nice: visitors' pages always come before a reel being converted.
    out, err, status = Open3.capture3("timeout", TIMEOUT.to_s, "nice", "-n", "10", *command)
    return out if status.success?

    Rails.logger.warn("[ReelTranscoder] #{command.first} failed: #{err.lines.last(3).join.strip}")
    raise Failed, "That video couldn't be converted. Try another file."
  end
end
