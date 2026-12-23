# frozen_string_literal: true

# Christmas 2026 on Brethreign (config/christmas_2026.yml):
#   9–13 Dec  "Carols on the way": a song of the day.
#   14–25 Dec "The 12 Days of Christmas": "On the Nth day before Christmas, my
#             True Love gave to me…" a gift, a verse and a song, counting down
#             to Christmas Day.
# Each morning (06:00 UTC · 7am Lagos · 6am London) the Brethreign page posts
# the day; only the first of the 12 Days and Christmas Day alert everyone.
# Self-contained for the season: remove this module, its job, controller,
# views, CSS and the YAML after Christmas.
module Christmas2026
  YEAR = 2026
  FIRST = Date.new(YEAR, 12, 9)
  CHRISTMAS = Date.new(YEAR, 12, 25)
  LAST_SHOWN = Date.new(YEAR, 12, 26) # the feed strip turns itself off after Boxing Day
  TAG = "Christmas 2026"
  OPT_OUT_KEY = "no-christmas-alerts"
  SEEN_PREFIX = "christmas-seen-"

  Song = Data.define(:title, :artist, :youtube_id, :url, :verified_author, :start) do
    def embed_url = "https://www.youtube-nocookie.com/embed/#{youtube_id}?rel=0&modestbranding=1&playsinline=1"
    def thumbnail_url = "https://i.ytimg.com/vi/#{youtube_id}/hqdefault.jpg"
    def label = "#{title}, #{artist}"
  end

  Day = Data.define(:date, :phase, :number, :title, :gift, :alert, :verse_ref, :verse, :reflection, :song) do
    def carols? = phase == "carols"
    def twelve? = phase == "twelve"
    def christmas? = date == CHRISTMAS
    def days_to_christmas = (CHRISTMAS - date).to_i
    def slug = date.iso8601

    # "On the 12th day before Christmas, my True Love gave to me…"
    def lead
      return "Carols on the way" if carols?
      return "On Christmas Day, my True Love gave to me…" if christmas?

      "On the #{number.ordinalize} day before Christmas, my True Love gave to me…"
    end

    def headline = twelve? ? gift.to_s.upcase_first : title

    def kicker
      return "Carols on the way · #{date.strftime('%-d %b')}" if carols?
      return "Day 1 of 12 · Christmas Day" if christmas?

      "Day #{number} of 12"
    end

    # The big badge at the top of /christmas. Carols count down the days to
    # Christmas; the 12 Days show their own count, so the two never disagree.
    def badge
      return "#{days_to_christmas} days to Christmas" if carols?
      return "Day 1 · Christmas Day 🎄" if christmas?

      "12 Days of Christmas · Day #{number}"
    end

    def card_kicker
      return "Carols on the way · #{date.strftime('%-d December')}" if carols?
      return "Day 1 · Christmas Day" if christmas?

      "12 Days of Christmas · Day #{number}"
    end

    def post_title
      if carols? then "🎶 Carols on the way · #{song.title}"
      elsif christmas? then "🎄 Merry Christmas! The 12 Days of Christmas · #{headline}"
      else "🎄 The 12 Days of Christmas · Day #{number}: #{headline}"
      end
    end
  end

  module_function

  def days
    @days ||= YAML.load_file(Rails.root.join("config/christmas_2026.yml"), permitted_classes: [ Date ]).map do |d|
      song = Song.new(**d.fetch("song").symbolize_keys.slice(:title, :artist, :youtube_id, :url, :verified_author, :start).reverse_merge(start: 0))
      Day.new(date: d["date"], phase: d["phase"], number: d["day"], title: d["title"], gift: d["gift"], alert: d["alert"],
              verse_ref: d["verse_ref"], verse: d["verse"], reflection: d["reflection"], song: song)
    end.freeze
  end

  def today = LagosDay.today

  def day_for(date) = days.find { |d| d.date == date }

  # The day shown as "today": the real day during the season, Christmas Day
  # afterwards (the page stays up as an archive), nil before it starts.
  def current(date = today)
    return if date < FIRST

    day_for(date) || days.last
  end

  def unlocked?(day, date = today) = day.date <= date

  def live?(date = today) = date.between?(FIRST, LAST_SHOWN)

  # Today's card can go on a Status while the season is live; after Boxing
  # Day the page stays up as an archive without the button.
  def sharing?(date = today) = live?(date)

  def days_to_christmas(date = today) = (CHRISTMAS - date).to_i

  def seen_key(date = today) = "#{SEEN_PREFIX}#{date.strftime('%Y%m%d')}"

  def seen?(user, date = today) = user.present? && user.dismissed_cards.include?(seen_key(date))

  # ── The morning post ────────────────────────────────────────────────

  def post!(now = Time.current)
    day = day_for(now.in_time_zone(LagosDay::ZONE).to_date)
    return unless day

    official = HousePost.page
    return unless official

    post = Post.find_by(page: official, title: day.post_title) ||
           HousePost.create!(post_html(day), tag: TAG, title: day.post_title)
    alert!(day, post) if post && day.alert.present?
    post
  end

  def post_html(day)
    h = HousePost.method(:h)
    song = day.song
    lead = day.twelve? ? "<div><em>#{h.(day.lead)}</em></div><div><strong>#{h.(day.headline)} 🎁</strong></div><div><br></div>" : ""
    "#{lead}" \
      "<div>“#{h.(day.verse)}” (#{h.(day.verse_ref)})</div><div><br></div>" \
      "<div>#{h.(day.reflection)}</div><div><br></div>" \
      "<div>🎶 <strong>Song of the day:</strong> <a href=\"#{h.(song.url)}\">#{h.(song.title)} · #{h.(song.artist)}</a></div>" \
      "<div><br></div><div>Listen, share it to your Status and see every day so far at " \
      "<a href=\"https://brethreign.com/christmas\">brethreign.com/christmas</a> 🎄</div>"
  end

  # ── Alerts: only the first of the 12 Days and Christmas Day ──────────

  def audience
    LandingNumbers.members_scope.where(active: true).where.not("? = ANY(users.dismissed_cards)", OPT_OUT_KEY)
  end

  def alert!(day, post)
    return 0 if day.alert.blank?

    told = Notification.where(notification_type: :christmas_countdown, notifiable: post).select(:user_id)
    count = 0
    audience.where.not(id: told).find_each do |user|
      Notification.create(user: user, notifiable: post, notification_type: :christmas_countdown)
      count += 1
    end
    count
  end

  def alert_text_for(post, emoji: true)
    day = days.find { |d| d.post_title == post.try(:title) }
    text = day&.alert.presence || "🎄 Christmas on Brethreign"
    emoji ? text : text.sub(/\A\p{Extended_Pictographic}\s*/, "")
  end

  # ── Share to my Status ──────────────────────────────────────────────

  def status_body(day)
    text = day.twelve? ? "#{day.lead} #{day.headline} 🎁" : "🎶 #{day.song.title} · #{day.song.artist}"
    "#{text}\n\n“#{day.verse.truncate(150, separator: ' ')}” #{day.verse_ref}".truncate(Status::TEXT_MAX)
  end

  # Today's card on the member's Status with the song attached at its chorus.
  # With the card picture (drawn in their browser, share/christmas_card.js) it's
  # a photo status; without one (no JavaScript) it falls back to a text card.
  # This member's live statuses made from this day's card (marked card: "christmas";
  # their other statuses, even with the same song, are never touched).
  def todays_statuses(user, day)
    user.statuses.live.where(card: "christmas", song_youtube_id: day.song.youtube_id)
  end

  def build_status(user, day, image: nil)
    song = { card: "christmas", song_url: day.song.url, song_title: day.song.title, song_artist: day.song.artist,
             song_youtube_id: day.song.youtube_id, song_start: day.song.start.to_i }
    if image
      # No caption: the card already carries the day's title, verse and song.
      status = user.statuses.build(kind: :photo, audience: :followers, **song,
                                   image_width: image.width, image_height: image.height, placeholder: image.placeholder)
      status.image.attach(io: image.io, filename: "christmas-#{day.slug}.webp", content_type: image.content_type)
      status
    else
      user.statuses.build(kind: :text, body: status_body(day), background: "evergreen", font: "serif", audience: :followers, **song)
    end
  end
end
