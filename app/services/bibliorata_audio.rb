# frozen_string_literal: true

require "net/http"

# The read-aloud for a Fellowship passage, from BiblioRata's Audio Bible
# (GET /audio/chapter on bibliorata.com, our sister app). It has no CORS, so
# we ask from the server and hand the page the audio's address, where the
# passage starts and stops in it, and when each verse starts.
#
# The human KJV reader (Dan Wagner, Audio Scriptures International, 1999)
# comes first; BiblioRata falls back to its own voices when a chapter has no
# recording. Their terms: credit the recording and never sell it.
#
# Never blocks a game: short timeouts, and any failure or a chapter still
# being prepared returns a Result without audio (the page then reads aloud
# with the phone's own voice, or hides Listen where it has none).
module BibliorataAudio
  DEFAULT_BASE = "https://bibliorata.com"
  VOICE = "human"
  OPEN_TIMEOUT = 2
  READ_TIMEOUT = 3
  CACHE_FOR = 12.hours
  HUMAN_CREDIT = "King James Version read by Dan Wagner, recorded in 1999 by Audio Scriptures International."
  OTHER_CREDIT = "Read aloud by BiblioRata's Audio Bible."

  # status: "ready" (audio is set), "preparing" (ask again soon), "untimed"
  # (ready, but BiblioRata hasn't worked out where the verses start yet),
  # or "failed".
  Result = Data.define(:status, :audio) do
    def ready? = status == "ready"
    def retry? = %w[preparing untimed].include?(status)
  end

  module_function

  def base_url
    (ENV["BIBLIORATA_URL"].presence || DEFAULT_BASE).chomp("/")
  end

  # Read-aloud is on hold for now: off unless FELLOWSHIP_AUDIO=on.
  def enabled?
    %w[on true 1 yes].include?(ENV["FELLOWSHIP_AUDIO"].to_s.downcase)
  end

  # The audio for a Fellowship::Passages::Passage, cached once it's ready.
  def for(passage)
    return Result.new(status: "failed", audio: nil) unless enabled?

    key = "fellowship/audio/v1/#{passage.osis}/#{passage.chapter}/#{passage.first_verse}-#{passage.last_verse}"
    cached = Rails.cache.read(key)
    return Result.new(status: "ready", audio: cached) if cached

    result = fetch(passage)
    Rails.cache.write(key, result.audio, expires_in: CACHE_FOR) if result.ready?
    result
  end

  def fetch(passage)
    body = get_json("/audio/chapter", translation: "KJV", osis: passage.osis, chapter: passage.chapter, voice: VOICE)
    return Result.new(status: "failed", audio: nil) unless body.is_a?(Hash) && body["ok"]
    return Result.new(status: "preparing", audio: nil) unless body["status"] == "ready" && body["url"].present?

    audio = clip(passage, body)
    audio ? Result.new(status: "ready", audio: audio) : Result.new(status: "untimed", audio: nil)
  rescue StandardError => e
    Rails.logger.warn("[BibliorataAudio] #{passage.reference}: #{e.class}: #{e.message}")
    Result.new(status: "failed", audio: nil)
  end

  # Where the passage sits in the chapter's audio: from its first verse to
  # the start of the verse after its last (or the end of the chapter).
  def clip(passage, body)
    timings = (body["timings"] || {}).transform_keys(&:to_s)
    starts = passage.verses.map { |v| timings[v.n.to_s] }
    return nil if starts.any?(&:nil?)

    duration = body["duration"].to_f
    stop = timings[(passage.last_verse + 1).to_s] || (duration.positive? ? duration : nil)
    return nil unless stop && stop.to_f > starts.first.to_f

    url = body["url"].to_s
    url = "#{base_url}#{url}" if url.start_with?("/")
    human = body["voice"] == VOICE
    {
      "url" => url,
      "start" => starts.first.to_f,
      "stop" => stop.to_f,
      "verses" => passage.verses.each_with_index.map { |v, i| { "n" => v.n, "at" => starts[i].to_f } },
      "voice" => body["voice"].to_s,
      "credit" => human ? HUMAN_CREDIT : OTHER_CREDIT
    }
  end

  def get_json(path, params)
    uri = URI("#{base_url}#{path}")
    uri.query = URI.encode_www_form(params)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                               open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) do |http|
      http.get(uri.request_uri, "Accept" => "application/json", "User-Agent" => "Brethreign Fellowship")
    end
    return nil unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end
end
