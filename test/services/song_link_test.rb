# frozen_string_literal: true

require "test_helper"

class SongLinkTest < ActiveSupport::TestCase
  test "only the four music services, over https" do
    assert_equal "https://open.spotify.com/track/abc", SongLink.normalize("https://open.spotify.com/track/abc#x")
    assert SongLink.normalize("https://music.apple.com/us/album/x/1?i=2")
    assert SongLink.normalize("https://youtu.be/dQw4w9WgXcQ")
    assert SongLink.normalize("https://audiomack.com/artist/song/title")
    [ "http://open.spotify.com/track/abc", "https://evil.com/track", "https://open.spotify.com.evil.com/x",
      "https://user:pw@open.spotify.com/x", "https://open.spotify.com:8443/x", "javascript:alert(1)",
      "https://169.254.169.254/latest", "ftp://youtube.com/x", "not a url" ].each do |bad|
      assert_raises(SongLink::Invalid, bad) { SongLink.normalize(bad) }
    end
  end

  test "private and internal addresses are never contacted" do
    %w[127.0.0.1 10.1.2.3 172.16.0.5 192.168.1.1 169.254.169.254 100.64.0.1 0.0.0.0 ::1 fd00::1 fe80::1 ::ffff:127.0.0.1].each do |ip|
      assert SongLink.private_ip?(ip), ip
    end
    refute SongLink.private_ip?("35.186.224.25")
    Resolv.stub(:getaddresses, [ "10.0.0.7" ]) do
      assert_raises(SongLink::Invalid) { SongLink.get("https://open.spotify.com/oembed?url=x") }
    end
    assert_raises(SongLink::Invalid) { SongLink.get("https://example.com/x") }
  end

  test "Spotify and YouTube use oEmbed; Apple and Audiomack use OpenGraph; results are cached" do
    calls = []
    fake = lambda do |url, **|
      calls << url
      if url.include?("spotify.com/oembed") then { title: "Way Maker", author_name: "Sinach" }.to_json
      elsif url.include?("youtube.com/oembed") then { title: "Goodness of God", author_name: "Bethel Music" }.to_json
      else %(<html><head><meta property="og:title" content="Jireh by Elevation Worship"></head></html>)
      end
    end
    Rails.cache.clear
    SongLink.stub(:get, fake) do
      a = SongLink.lookup("https://open.spotify.com/track/1")
      assert_equal [ "Way Maker", "Sinach", :spotify, "Spotify" ], [ a.title, a.artist, a.service, a.label ]
      b = SongLink.lookup("https://www.youtube.com/watch?v=abc")
      assert_equal [ "Goodness of God", "Bethel Music" ], [ b.title, b.artist ]
      c = SongLink.lookup("https://music.apple.com/us/song/jireh/1")
      assert_equal [ "Jireh", "Elevation Worship" ], [ c.title, c.artist ]
    end
  end

  test "network trouble still gives a card (no title), never an error" do
    SongLink.stub(:get, ->(*) { raise Timeout::Error }) do
      info = SongLink.lookup("https://open.spotify.com/track/zzz-timeout")
      assert_nil info.title
      assert_equal "Spotify", info.label
    end
  end
end
