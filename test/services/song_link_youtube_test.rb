# frozen_string_literal: true

require "test_helper"

class SongLinkYoutubeTest < ActiveSupport::TestCase
  test "finds the video id in every YouTube link shape" do
    {
      "https://www.youtube.com/watch?v=qJ_MGWio-vc" => "qJ_MGWio-vc",
      "https://youtu.be/qJ_MGWio-vc?t=60" => "qJ_MGWio-vc",
      "https://m.youtube.com/watch?v=qJ_MGWio-vc&t=1m" => "qJ_MGWio-vc",
      "https://music.youtube.com/watch?v=qJ_MGWio-vc&list=x" => "qJ_MGWio-vc",
      "https://www.youtube.com/shorts/qJ_MGWio-vc" => "qJ_MGWio-vc",
      "https://www.youtube.com/embed/qJ_MGWio-vc" => "qJ_MGWio-vc"
    }.each { |url, id| assert_equal id, SongLink.youtube_id(url), url }
    assert_nil SongLink.youtube_id("https://open.spotify.com/track/abc")
    assert_nil SongLink.youtube_id("https://www.youtube.com/watch?v=<script>")
    assert_nil SongLink.youtube_id("https://evil.com/watch?v=qJ_MGWio-vc")
  end

  test "reads start times from ?t= and &start= in every format" do
    {
      "https://youtu.be/x?t=90" => 90, "https://youtu.be/x?t=90s" => 90, "https://youtu.be/x?t=1m30s" => 90,
      "https://youtu.be/x?t=1h2m3s" => 3723, "https://www.youtube.com/watch?v=x&start=45" => 45,
      "https://www.youtube.com/watch?v=x#t=1m5s" => 65, "https://youtu.be/x?t=01:30" => 90
    }.each { |url, seconds| assert_equal seconds, SongLink.start_from(url), url }
    assert_nil SongLink.start_from("https://youtu.be/x")
    assert_nil SongLink.parse_time("soon")
    assert_equal SongLink::MAX_START, SongLink.parse_time("99h")
  end

  test "a status with a YouTube song gets the id and start; the author's pick wins over ?t=" do
    user = create_member("yt_author")
    s = user.statuses.build(kind: :text, body: "On repeat", background: "night", song_url: "https://youtu.be/qJ_MGWio-vc?t=1m")
    s.attach_youtube
    assert_equal [ "qJ_MGWio-vc", 60 ], [ s.song_youtube_id, s.song_start ]
    s.song_start = 75
    s.attach_youtube
    assert_equal 75, s.song_start
    s2 = user.statuses.build(kind: :text, body: "x", background: "night", song_url: "https://open.spotify.com/track/1")
    s2.attach_youtube
    assert_nil s2.song_youtube_id
    assert_nil s2.song_start
  end
end
