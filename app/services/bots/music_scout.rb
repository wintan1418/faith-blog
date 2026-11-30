# frozen_string_literal: true

module Bots
  # Brethreign Music: each day, a few gospel and worship songs from a hand-picked
  # list of artists (well-loved names, classics, deeper cuts and African gospel), found
  # on Apple's free iTunes Search API (no key). Each card has a 30-second
  # preview and links to Apple Music, Spotify and YouTube. The artist list is
  # the gate: only artists below are ever posted. Admins can hide any song.
  class MusicScout
    SEARCH = "https://itunes.apple.com/search"
    SITE = "https://music.apple.com/"
    PER_DAY = 4
    TURNS = %w[worship classics gems africa].freeze

    ARTISTS = {
      "worship" => [
        "Hillsong Worship", "Hillsong UNITED", "Lauren Daigle", "Elevation Worship", "Maverick City Music",
        "Bethel Music", "Phil Wickham", "Kari Jobe", "CeCe Winans", "Tasha Cobbs Leonard", "Chris Tomlin",
        "Brooke Ligertwood", "Cody Carnes", "Brandon Lake", "Jesus Culture", "Planetshakers", "Matt Redman",
        "Travis Greene", "Tauren Wells", "for KING & COUNTRY", "Kirk Franklin", "Jonathan McReynolds",
        "Chandler Moore", "Naomi Raine", "Hillsong Young & Free", "Passion"
      ],
      "classics" => [
        "Ron Kenoly", "Steve Fry", "Don Moen", "Kent Henry", "Darlene Zschech", "Alvin Slaughter",
        "Lenny LeBlanc", "Bob Fitts", "Twila Paris", "Keith Green", "Andraé Crouch", "Paul Baloche",
        "Michael W. Smith", "Rich Mullins", "Fernando Ortega", "Brian Doerksen", "Vineyard Worship",
        "Integrity's Hosanna! Music", "Delirious?", "Matt Maher", "Israel & New Breed", "Fred Hammond",
        "Marvin Sapp", "Donnie McClurkin", "Hezekiah Walker", "The Brooklyn Tabernacle Choir"
      ],
      "africa" => [
        "Nathaniel Bassey", "Dunsin Oyekan", "Sinach", "Moses Bliss", "Mercy Chinwo", "Tim Godfrey",
        "Victoria Orenze", "Theophilus Sunday", "Frank Edwards", "Ada Ehi", "Judikay", "Joe Mettle", "Eben",
        "Limoblaze", "Sunmisola Agbebi", "Prospa Ochimana", "Minister GUC", "Lawrence Oyor", "Israel Mbonyi",
        "Joyous Celebration", "Benjamin Dube", "Tope Alabi", "Gaise Baba", "Bukola Bekes"
      ],
      "gems" => [
        "Bryan & Katie Torwalt", "Katie Torwalt", "Jonathan David & Melissa Helser", "Steffany Gretzinger",
        "Amanda Cook", "Housefires", "UPPERROOM", "Jenn Johnson", "Leeland", "Kim Walker-Smith", "Jeremy Riddle",
        "Kristene DiMarco", "Rita Springer", "Josh Garrels", "Audrey Assad", "Ellie Holcomb", "Rend Collective",
        "All Sons & Daughters", "Shane & Shane", "The Belonging Co", "Pat Barrett", "Benjamin William Hastings",
        "John Mark McMillan", "Taya", "Sandra McCracken", "Josh Baldwin"
      ]
    }.freeze

    POSTS = {
      "worship" => [
        "A song for today: %{song} by %{artist}. Put it on and let it minister. Which line stays with you?",
        "Worship break 🎵 %{song} by %{artist}. Who else has this one on repeat?",
        "%{song} by %{artist}. Where were you the first time you heard it?"
      ],
      "africa" => [
        "From the African gospel scene: %{song} by %{artist}. Turn it up! What's your favourite song from them?",
        "%{song} by %{artist}. The kind of worship that fills a room. Have you sung this in church?",
        "Gospel from home 🎵 %{song} by %{artist}. Who introduced you to their music?"
      ],
      "classics" => [
        "A classic that never gets old: %{song} by %{artist}. Who remembers singing this in church?",
        "Throwback worship 🎵 %{song} by %{artist}. What memories does it bring back?",
        "%{song} by %{artist}. They don't write them like this anymore. Still on your playlist?"
      ],
      "gems" => [
        "A hidden gem: %{song} by %{artist}. Have you heard it before?",
        "Not everyone knows this one. %{song} by %{artist}. Give it a quiet listen and tell us what you think.",
        "Deep cut 🎵 %{song} by %{artist}. Which lesser-known worship song should everyone hear?"
      ]
    }.freeze

    Song = Data.define(:artist, :name, :album, :year, :artwork, :preview, :apple_url, :topic)

    def self.call(...) = new.call(...)

    # Posts up to `count` new songs, each from a different artist, live now.
    def call(count: PER_DAY, at: Time.current)
      posted = []
      queue.each do |topic, artist|
        break if posted.size >= count

        song = fresh_song(artist, topic)
        next unless song

        item = save(song, at: at - posted.size.minutes)
        posted << item if item
      end
      posted
    end

    def save(song, at: Time.current)
      BotItem.create!(
        bot_source: self.class.source, bot: "music", topic: song.topic, title: song.name.truncate(250),
        summary: format(POSTS.fetch(song.topic).sample, song: song.name, artist: song.artist),
        url: song.apple_url, url_digest: BotItem.digest_for(song.apple_url), image_url: song.artwork,
        status: :live, published_at: at,
        details: {
          "artist" => song.artist, "album" => song.album, "year" => song.year, "preview_url" => song.preview,
          "song_key" => song_key(song.artist, song.name),
          "spotify_url" => "https://open.spotify.com/search/#{ERB::Util.url_encode("#{song.name} #{song.artist}")}",
          "youtube_url" => "https://www.youtube.com/results?search_query=#{CGI.escape("#{song.artist} #{song.name}")}"
        }.compact
      )
    rescue ActiveRecord::RecordInvalid => e
      Rails.logger.info("[music] skipped #{song.name}: #{e.message}")
      nil
    end

    def self.source
      BotSource.find_or_create_by!(url: SITE) do |s|
        s.bot = "music"
        s.name = "Apple Music"
        s.format = "itunes"
      end
    end

    private

    # Topics take turns (worship, classics, gems, African gospel), artists
    # shuffled within each, so a day mixes them all.
    def queue
      lists = TURNS.map { |topic| ARTISTS.fetch(topic).shuffle.map { |a| [ topic, a ] } }
      lists.first.zip(*lists.drop(1)).flatten(1).compact
    end

    # One of the artist's popular songs we haven't posted yet.
    def fresh_song(artist, topic)
      posted = BotItem.where(bot: "music").pluck(Arel.sql("details->>'song_key'")).compact.to_set
      search(artist, topic).reject { |s| posted.include?(song_key(s.artist, s.name)) }.first(8).sample
    rescue Http::Error, JSON::ParserError => e
      Rails.logger.warn("[music] #{artist}: #{e.class}: #{e.message}")
      nil
    end

    def search(artist, topic)
      url = "#{SEARCH}?#{{ term: artist, entity: "song", attribute: "artistTerm", limit: 40, country: "US" }.to_query}"
      wanted = artist.downcase
      JSON.parse(Http.get(url, accept: "application/json")).fetch("results", []).filter_map do |r|
        next unless r["artistName"].to_s.downcase.include?(wanted)
        next if r["trackExplicitness"] == "explicit" || r["previewUrl"].blank? || r["trackViewUrl"].blank?
        next if r["trackName"].to_s.match?(/karaoke|instrumental|backing track|reprise|interlude|intro\b/i)

        Song.new(artist: r["artistName"], name: r["trackName"], album: r["collectionName"].to_s.delete_suffix(" - Single").delete_suffix(" - EP"),
                 year: r["releaseDate"].to_s[0, 4].presence, artwork: r["artworkUrl100"].to_s.sub("100x100bb", "600x600bb").presence,
                 preview: r["previewUrl"], apple_url: r["trackViewUrl"].sub(/[?&]uo=\d+/, ""), topic: topic)
      end.uniq { |s| song_key(s.artist, s.name) }
    end

    # "Way Maker (Live)" and "Way Maker" are one song.
    def song_key(artist, name)
      "#{artist.downcase.split(/\s*[&,]\s*|\s+feat\.?\s+/).first}|#{name.downcase.sub(/\s*[(\[].*\z/, '').strip}"
    end
  end
end
