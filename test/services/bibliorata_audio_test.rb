# frozen_string_literal: true

require "test_helper"

# BiblioRata's read-aloud for a passage, with the HTTP call stubbed: where
# the passage sits in the chapter's audio, and every way it can fail.
class BibliorataAudioTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  PASSAGE = Fellowship::Passages.find("john-15-4-5")
  READY = {
    "ok" => true, "status" => "ready", "url" => "/rails/active_storage/blobs/proxy/abc/43_john_015.mp3",
    "timings" => { "1" => 5.34, "4" => 23.6, "5" => 33.94, "6" => 44.76 }, "duration" => 218.5, "voice" => "human"
  }.freeze

  # Read-aloud is off by default for now; these tests cover it switched on.
  setup { ENV["FELLOWSHIP_AUDIO"] = "on" }
  teardown { ENV.delete("FELLOWSHIP_AUDIO") }

  test "read-aloud is off unless switched on" do
    ENV.delete("FELLOWSHIP_AUDIO")
    refute BibliorataAudio.enabled?
    with_response(READY) do |calls|
      refute BibliorataAudio.for(PASSAGE).ready?
      assert_empty calls
    end
  end

  def with_response(body = nil, raises: nil)
    calls = []
    fake = lambda do |path, params|
      calls << [ path, params ]
      raise raises if raises

      body
    end
    BibliorataAudio.stub(:get_json, fake) { yield calls }
  end

  test "a ready chapter gives the passage's clip, verse starts and the reader's credit" do
    with_response(READY) do |calls|
      result = BibliorataAudio.fetch(PASSAGE)
      assert result.ready?
      audio = result.audio
      assert_equal "https://bibliorata.com/rails/active_storage/blobs/proxy/abc/43_john_015.mp3", audio["url"]
      assert_equal 23.6, audio["start"]
      assert_equal 44.76, audio["stop"], "stops where verse 6 starts"
      assert_equal [ { "n" => 4, "at" => 23.6 }, { "n" => 5, "at" => 33.94 } ], audio["verses"]
      assert_equal BibliorataAudio::HUMAN_CREDIT, audio["credit"]
      assert_equal [ [ "/audio/chapter", { translation: "KJV", osis: "John", chapter: 15, voice: "human" } ] ], calls
    end
  end

  test "the last verses of a chapter run to the end of the audio" do
    body = READY.merge("timings" => { "4" => 23.6, "5" => 33.94 }, "duration" => 50.0, "voice" => "google:en-GB-Neural2-B")
    with_response(body) do
      audio = BibliorataAudio.fetch(PASSAGE).audio
      assert_equal 50.0, audio["stop"]
      assert_equal BibliorataAudio::OTHER_CREDIT, audio["credit"], "the recording credit is only for the recording"
    end
  end

  test "preparing, untimed, refused and broken all come back without audio" do
    with_response(READY.merge("status" => "preparing", "url" => nil)) { assert_equal "preparing", BibliorataAudio.fetch(PASSAGE).status }
    with_response(READY.merge("timings" => nil)) { assert_equal "untimed", BibliorataAudio.fetch(PASSAGE).status }
    with_response({ "ok" => false, "status" => "unavailable" }) { assert_equal "failed", BibliorataAudio.fetch(PASSAGE).status }
    with_response(nil) { assert_equal "failed", BibliorataAudio.fetch(PASSAGE).status }
    with_response(raises: Net::ReadTimeout) do
      result = BibliorataAudio.fetch(PASSAGE)
      assert_equal "failed", result.status
      assert_nil result.audio
    end
    assert BibliorataAudio::Result.new(status: "untimed", audio: nil).retry?
  end

  test "the address is configurable and the feature can be switched off" do
    ENV["BIBLIORATA_URL"] = "http://bibliorata.test/"
    with_response(READY) { assert BibliorataAudio.fetch(PASSAGE).audio["url"].start_with?("http://bibliorata.test/rails/") }
    ENV["FELLOWSHIP_AUDIO"] = "off"
    with_response(READY) do |calls|
      refute BibliorataAudio.for(PASSAGE).ready?
      assert_empty calls
    end
  ensure
    ENV.delete("BIBLIORATA_URL")
    ENV.delete("FELLOWSHIP_AUDIO")
  end

  test "the warm-up job stores ready audio on the game and asks again for the rest" do
    host = create_member("ba_host")
    game = FellowshipGame.create!(host: host, theme: "abiding")
    ready = ->(passage) { passage.id == PASSAGE.id ? BibliorataAudio::Result.new(status: "ready", audio: { "url" => "x" }) : BibliorataAudio::Result.new(status: "preparing", audio: nil) }
    BibliorataAudio.stub(:for, ready) do
      assert_enqueued_with(job: FellowshipAudioJob) { FellowshipAudioJob.perform_now(game) }
    end
    assert_equal({ "url" => "x" }, game.reload.audio[PASSAGE.id])
    assert_equal 1, game.audio.size
  end
end
