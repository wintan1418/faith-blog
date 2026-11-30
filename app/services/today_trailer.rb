# frozen_string_literal: true

# "Brethreign today": the best of the last day or two, as slides for a short
# vertical trailer video the admin makes at /admin/trailer and shares to
# WhatsApp, Instagram, TikTok, X and LinkedIn. The video itself is drawn in
# the browser (app/javascript/share/today_trailer.js).
#
# Only public, signed (not anonymous) breaths are offered, the same rule as
# share images (ShareCard): nothing private ever leaves Brethreign.
class TodayTrailer
  BREATH_WINDOW = 48.hours
  BREATHS = 12          # candidates offered
  DEFAULT_BREATHS = 3   # ticked to start with

  Slide = Data.define(:id, :type, :label, :checked, :data)

  def initialize(sharer:, urls:)
    @sharer = sharer
    @urls = urls
  end

  def slides
    [ verse_slide, *breath_slides, screen_slides, piece_slides("work", "Work", 3.days),
      piece_slides("news", "Tech & AI", 2.days, topic: "tech"), piece_slides("courses", "Free course", 14.days),
      stats_slide ].flatten.compact
  end

  def as_json(*)
    {
      date_label: Time.current.in_time_zone("Africa/Lagos").strftime("%A %-d %B"),
      link_label: "brethreign.com",
      qr: ShareCard.qr_modules("https://brethreign.com"),
      slides: slides.map(&:to_h)
    }
  end

  private

  def verse_slide
    verse = BibleVerse.of_the_day
    return unless verse

    Slide.new(id: "verse", type: "verse", label: "Verse of the day · #{verse.reference}", checked: true,
              data: { text: verse.text.to_s.squish, reference: verse.reference })
  end

  # Most loved first: likes, comments and people praying along, recent and public.
  def breath_slides
    posts = Post.published.where(anonymous: false, published_at: BREATH_WINDOW.ago..)
                .order(Arel.sql("likes_count * 2 + comments_count * 3 + intercessions_count * 2 DESC, published_at DESC"))
                .limit(BREATHS * 3).to_a
                .select { |p| p.visible_to?(nil) && p.content.to_plain_text.squish.length >= 20 }
                .first(BREATHS)
    posts.each_with_index.map do |post, i|
      card = ShareCard.new(post, sharer: @sharer, urls: @urls).as_json
      who = post.page&.name || post.user&.display_name || post.user&.username
      Slide.new(id: "breath-#{post.id}", type: "breath", checked: i < DEFAULT_BREATHS, data: { card: card },
                label: "#{who}: #{post.title.presence || post.content.to_plain_text.squish.truncate(90)} " \
                       "(#{post.likes_count} likes, #{post.comments_count} comments)")
    end
  end

  def screen_slides
    BotItem.live.where(bot: "screen").order(published_at: :desc).limit(4).map.with_index do |item, i|
      Slide.new(id: "screen-#{item.id}", type: "screen", checked: i.zero?, label: "Film pick: #{item.title}",
                data: { title: item.title, meta: item.screen_meta, where: item.where_to_watch,
                        think: item.discernment, summary: item.summary, poster: poster_data(item.image_url) })
    end
  end

  def piece_slides(bot, label, fresh, topic: nil)
    scope = BotItem.live.includes(:bot_source).where(bot: bot, published_at: fresh.ago..)
    scope = scope.where(topic: topic) if topic
    scope.order(likes_count: :desc, published_at: :desc).limit(3).map.with_index do |item, i|
      Slide.new(id: "#{bot}-#{item.id}", type: "piece", checked: i.zero?, label: "#{label}: #{item.title}",
                data: { label: label, title: item.title, summary: item.summary, source: item.source_name })
    end
  end

  def stats_slide
    since = 24.hours.ago
    lines = [
      [ User.count, "members" ],
      [ Post.published.where(published_at: since..).count, "breaths today" ],
      [ Comment.where(created_at: since..).count + Message.where(created_at: since..).count, "conversations today" ]
    ].select { |n, _| n.positive? }
    Slide.new(id: "stats", type: "stats", label: "Today in numbers", checked: true,
              data: { lines: lines.map { |n, words| { number: ActiveSupport::NumberHelper.number_to_delimited(n), words: words } } })
  end

  # Posters come from TMDB; a data URL keeps the video canvas clean whatever
  # that server's CORS headers say.
  def poster_data(url)
    return if url.blank?

    bytes = Bots::Http.get(url, accept: "image/*", binary: true)
    return if bytes.bytesize > 600.kilobytes

    "data:image/jpeg;base64,#{Base64.strict_encode64(bytes)}"
  rescue Bots::Http::Error
    nil
  end
end
