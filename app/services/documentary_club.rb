# frozen_string_literal: true

require "open-uri"

# Documentary Club: every evening, a well-reviewed documentary (TMDB) that a
# family could watch together: nature, history, science, faith, sport and
# true stories. Never true crime, war atrocities, cults or adult themes.
module DocumentaryClub
  TAG = "Documentary Club"
  TITLE_PREFIX = "Documentary: "
  GENRE = 99 # TMDB "Documentary"
  OK_RATINGS = [ nil, "G", "PG", "PG-13", "TV-G", "TV-Y", "TV-PG", "TV-14", "NR" ].freeze
  AVOID = /\b(?:murder\w*|kill\w*|serial|crime\w*|criminal\w*|cult\w*|drug\w*|cartel\w*|porn\w*|sex\w*|nud\w*|prison\w*|
             abuse\w*|rape\w*|torture\w*|genocide|holocaust|massacre\w*|terror\w*|suicide|overdose|conspiracy|scam\w*|
             heist|mafia|gang\w*|executed|death\s+row|horror|paranormal|ghost\w*|occult|witch\w*|satan\w*|
             nazi\w*|auschwitz|concentration\s+camps?|extermination|slaughter\w*)\b/ix
  LAGOS = "Africa/Lagos"

  module_function

  def posts = Post.joins(:tags).where(tags: { name: TAG.downcase })

  # At most one every few hours; config/recurring.yml sets how many a day.
  def posted_recently? = posts.where(created_at: 3.hours.ago..).exists?

  def suitable?(t)
    !t.adult && t.overview.present? && t.overview.length > 80 && OK_RATINGS.include?(t.rating) &&
      !"#{t.title} #{t.overview}".match?(AVOID) && t.genres.include?("Documentary")
  end

  def pick
    seen = posts.pluck(:title).to_set
    ids = candidates("movie", pages: 5) + candidates("tv", pages: 1)
    ids.shuffle.each do |id, kind|
      t = Bots::Tmdb.details(id, kind)
      return t if suitable?(t) && seen.exclude?(title_for(t))
    rescue StandardError => e
      Rails.logger.warn("[documentary club] #{id}: #{e.class}")
    end
    nil
  end

  # A random page of well-voted documentaries; page 1 if that page is empty
  # (TMDB only has a few pages at this vote count, fewer for series).
  def candidates(kind, pages:)
    found = Bots::Tmdb.discover(kind, genres: GENRE, page: rand(1..pages))
    found.presence || Bots::Tmdb.discover(kind, genres: GENRE, page: 1)
  end

  def title_for(t) = "#{TITLE_PREFIX}#{t.title}#{" (#{t.year})" if t.year.present?}"

  def html(t)
    esc = ->(x) { ERB::Util.html_escape(x.to_s.squish) }
    facts = [ (t.kind == "tv" ? "Series" : "Film"), t.rating, t.by && "by #{t.by}" ].compact_blank.join(" · ")
    parts = [ "<div><em>#{esc.(facts)}</em></div><div><br></div>", "<div>#{esc.(t.overview)}</div><div><br></div>" ]
    parts << "<div><strong>Where to watch:</strong> #{esc.(Array(t.where).join(', '))}</div><div><br></div>" if Array(t.where).any?
    parts << "<div><strong>Talk about it:</strong> What did it teach you, or change in how you see the world?</div><div><br></div>"
    parts << %(<div><em>Film data and posters from <a href="#{esc.(t.url)}">TMDB</a>. Check the rating and content notes before watching with children.</em></div>)
    parts.join
  end

  def post!
    return if posted_recently? || !Bots::Tmdb.configured?

    t = pick or return
    post = BotPages.post!(:docs, title: title_for(t), html: html(t), tags: TAG)
    attach_poster(post, t) if post && t.poster_url
    post
  end

  def attach_poster(post, t)
    io = URI.parse(t.poster_url).open(open_timeout: 5, read_timeout: 15)
    post.images.attach(io: io, filename: "poster.jpg", content_type: "image/jpeg")
  rescue StandardError => e
    Rails.logger.warn("[documentary club] poster: #{e.class}")
  end
end
