# frozen_string_literal: true

require "test_helper"

# Brethreign Music (songs from a chosen list of artists, with a preview and
# where to listen, plus free music lessons) and Brethreign Tech (free coding,
# cyber security, AI and cloud learning).
class MusicTechBotsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def itunes(artist)
    { "results" => [
      { "artistName" => artist, "trackName" => "Yahweh Sabaoth", "collectionName" => "Yahweh Sabaoth - EP",
        "releaseDate" => "2023-11-03T12:00:00Z", "trackExplicitness" => "notExplicit",
        "artworkUrl100" => "https://is1-ssl.mzstatic.com/image/thumb/a/100x100bb.jpg",
        "previewUrl" => "https://audio-ssl.itunes.apple.com/preview.m4a",
        "trackViewUrl" => "https://music.apple.com/us/album/#{artist.parameterize}/1717669471?i=1717669472&uo=4" },
      { "artistName" => artist, "trackName" => "Yahweh Sabaoth (Instrumental)", "trackExplicitness" => "notExplicit",
        "previewUrl" => "https://audio-ssl.itunes.apple.com/x.m4a", "trackViewUrl" => "https://music.apple.com/us/album/#{artist.parameterize}-x/1?i=2" },
      { "artistName" => "Someone Else", "trackName" => "Cover", "trackExplicitness" => "notExplicit",
        "previewUrl" => "https://audio-ssl.itunes.apple.com/y.m4a", "trackViewUrl" => "https://music.apple.com/us/album/y/1?i=3" }
    ] }.to_json
  end

  setup do
    @member = User.create!(username: "music_member", email: "music-member@example.com", password: SecureRandom.base58(16))
  end

  def scout(count)
    Bots::Http.stub(:get, ->(url, **) { itunes(CGI.parse(URI(url).query)["term"].first) }) { Bots::MusicScout.call(count: count) }
  end

  test "songs come only from the chosen artists, once each, with preview and listen links" do
    songs = scout(4)
    assert_equal 4, songs.size
    song = songs.first
    assert song.live?
    assert_equal "Yahweh Sabaoth", song.title
    assert_equal 4, songs.map { |s| s.details["artist"] }.uniq.size
    assert_equal %w[worship classics gems africa], songs.map(&:topic)
    assert_equal "https://is1-ssl.mzstatic.com/image/thumb/a/600x600bb.jpg", song.image_url
    assert_not_includes song.url, "uo="
    assert_equal [ "Apple Music", "Spotify", "YouTube" ], song.listen_links.keys
    assert songs.none? { |s| s.title.include?("Instrumental") }
    assert_equal Bots::MusicScout::ARTISTS.values.flatten.size, scout(500).size + 4, "one song per artist, never repeated"
  end

  test "a song card plays a preview and links out; it appears in Updates › Music" do
    scout(1)
    sign_in @member
    get feed_updates_path(bot: "music")
    assert_select ".fc-song .fc-bot-title", text: "Yahweh Sabaoth"
    assert_select "audio.fc-song-preview[src='https://audio-ssl.itunes.apple.com/preview.m4a']"
    assert_select ".fc-song-links a", count: 3
    assert_select ".fc-bot-filters.is-topics a", text: "Hidden gems"
  end

  test "the library shares free learning a few at a time, in order, then starts again" do
    music = Bots::Library.entries("music")
    tech = Bots::Library.entries("tech")
    assert music.all? { |e| Bots::Catalog::MUSIC_TOPICS.key?(e["topic"]) && e["url"].start_with?("https://") }
    assert tech.all? { |e| Bots::Catalog::TECH_TOPICS.key?(e["topic"]) && e["url"].start_with?("https://") }

    first = Bots::Library.drip("tech", count: 2)
    assert_equal tech.first(2).map { |e| e["title"] }, first.map(&:title)
    assert_equal tech[2]["title"], Bots::Library.drip("tech").first.title

    sign_in @member
    get feed_updates_path(bot: "tech")
    assert_select ".fc-bot-title", text: tech.first["title"]
    assert_select ".fc-free-tag", text: "Free"
    assert_select ".fc-bot-read", text: /Start learning free/

    Bots::Library.drip("tech", count: tech.size) # the rest
    assert_equal tech.first["title"], Bots::Library.drip("tech").first.title, "starts again from the top"
  end

  test "the daily job posts songs, a lesson and tech courses; the hourly refresh never reads them" do
    Bots::Http.stub(:get, ->(url, **) { itunes(CGI.parse(URI(url).query)["term"].first) }) { DailyPicksJob.perform_now }
    assert_equal 4, BotItem.where(bot: "music", topic: %w[worship classics gems africa]).count
    assert_equal 1, BotItem.where(bot: "music", topic: "learn").count
    assert_equal 2, BotItem.where(bot: "tech").count
    assert_not_includes Bots::Catalog.feed_keys, "music"
    assert_includes Bots::Catalog.feed_keys, "tech"
    assert_empty BotSource.where(bot: "tech", format: BotSource::READ_FORMATS).where(format: "curated")
  end

  test "every pick has a Share menu linking to its own page, which guests can open and join from" do
    song = scout(1).first
    sign_in @member
    get feed_updates_path(bot: "music")
    assert_select "##{ActionView::RecordIdentifier.dom_id(song)} [data-controller=share][data-share-url-value=?]",
                  bot_item_page_url(song, ref: @member.username)
    sign_out @member

    get bot_item_page_path(song, ref: @member.username)
    assert_response :success
    assert_select "h1, .fc-song .fc-bot-title", text: "Yahweh Sabaoth"
    assert_select "audio.fc-song-preview"
    assert_select ".fc-pick-invite", text: /shared this with you/
    assert_select ".fc-pick-join a[href=?]", new_user_registration_path
    assert_select "meta[property='og:title'][content*='Yahweh Sabaoth']"

    song.update!(status: :hidden)
    get bot_item_page_path(song)
    assert_response :not_found
  end
end
