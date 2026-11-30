# frozen_string_literal: true

module Bots
  # Brethreign Screen: once a week, finds films and series worth recommending
  # (this week's popular titles plus well-loved family and drama), asks the AI
  # editor to write a short post, content notes and a discernment note, and
  # leaves each one PENDING. Nothing reaches members until an admin approves it
  # at /admin/bots (see Admin::BotsController#review).
  class ScreenScout
    TASK_MARKER = "[TASK:SCREEN_EDITOR]"
    PER_RUN = 6
    LOOK_AT = 14 # titles sent to the editor per run
    FAMILY = "10751"
    DRAMA = "18"

    SYSTEM_PROMPT = <<~PROMPT.freeze
      #{TASK_MARKER}
      You suggest films and TV series for Brethreign, a calm Christian community
      of adults and families around the world. An editor will review every pick.

      Keep a title only if it fits one category:
      - "faith": stories of faith, the Bible, Christian lives;
      - "everyday": wholesome, uplifting or thoughtful films for families and adults
        (courage, family, work, overcoming, history, kindness);
      - "discernment": popular titles whose ideas deserve discussion with a biblical
        lens (worldview, propaganda, technology, power, truth), even if mature.
      Leave out anything centred on sex or nudity, horror or gore for its own sake,
      the occult presented as good, or mockery of faith.

      For each kept title write:
      - "post": 2 or 3 warm, plain sentences inviting people to watch and talk,
        ending with a question; no spoilers; at most 320 characters; no hashtags;
      - "content_notes": honest notes on violence, language, sexual content or
        disturbing themes, and who it suits (families, teens, adults only);
      - "discernment": one or two sentences on the ideas worth thinking about.

      Return ONLY JSON:
      {"picks":[{"id":<number>,"category":"faith|everyday|discernment","post":"...","content_notes":"...","discernment":"..."}]}
    PROMPT

    def self.call(...) = new.call(...)

    # Adds one title by name (used to load hand-picked titles). Returns the item.
    def self.add(name:, kind:, topic:, post:, content_notes: nil, discernment: nil, year: nil, status: :pending)
      title = Tmdb.search(name, kind, year: year)
      raise ArgumentError, "No TMDB match for #{name}" unless title

      new.save(title, topic: topic, post: post, content_notes: content_notes, discernment: discernment, status: status)
    end

    def call(limit: PER_RUN)
      return [] unless Tmdb.configured?

      ids = (Tmdb.trending("movie") + Tmdb.trending("tv") +
             Tmdb.discover("movie", genres: FAMILY, page: rand(1..5)) + Tmdb.discover("tv", genres: DRAMA, page: rand(1..5))).uniq
      seen = BotItem.where(bot: "screen").pluck(:url_digest).to_set
      titles = ids.lazy.map { |id, kind| [ id, kind, "#{Tmdb::SITE}/#{kind}/#{id}" ] }
                  .reject { |_, _, url| seen.include?(BotItem.digest_for(url)) }
                  .first(LOOK_AT)
                  .filter_map { |id, kind, _| Tmdb.details(id, kind) rescue nil }
                  .reject(&:adult)
      return [] if titles.empty?

      picks(titles).first(limit).filter_map do |title, p|
        save(title, topic: p["category"], post: p["post"], content_notes: p["content_notes"], discernment: p["discernment"])
      end
    rescue Http::Error, JSON::ParserError => e
      Rails.logger.warn("[screen] scout failed: #{e.class}: #{e.message}")
      []
    end

    def save(title, topic:, post:, content_notes: nil, discernment: nil, status: :pending)
      topic = topic.to_s.presence_in(Catalog::SCREEN_TOPICS.keys) || "everyday"
      item = BotItem.find_or_initialize_by(url_digest: BotItem.digest_for(title.url))
      item.assign_attributes(
        bot_source: self.class.source, bot: "screen", topic: topic, title: title.title.truncate(250),
        summary: post.to_s.squish.truncate(400).presence || title.overview.truncate(300), url: title.url,
        image_url: title.poster_url, status: status, published_at: Time.current,
        details: {
          "kind" => (title.kind == "movie" ? "Film" : "Series"), "year" => title.year, "rating" => title.rating,
          "by" => title.by, "where" => title.where, "genres" => title.genres, "tmdb_id" => title.tmdb_id,
          "content_notes" => content_notes.to_s.squish.presence, "discernment" => discernment.to_s.squish.presence
        }.compact
      )
      item.save!
      item
    rescue ActiveRecord::RecordInvalid => e
      Rails.logger.info("[screen] skipped #{title.title}: #{e.message}")
      nil
    end

    def self.source
      BotSource.find_or_create_by!(url: "#{Tmdb::API}/") do |s|
        s.bot = "screen"
        s.name = "TMDB"
        s.format = "tmdb"
      end
    end

    private

    # [[Title, pick_hash], ...] — the AI's choices, or (offline) every title with its overview, all left for review.
    def picks(titles)
      return titles.map { |t| [ t, { "category" => "everyday", "post" => t.overview } ] } if Ai::Moderation::Client.stub?

      raw = Ai::Moderation::Client.call(system: SYSTEM_PROMPT, user: user_prompt(titles), max_tokens: 2500)
      text = Array(raw["content"]).find { |c| c["type"] == "text" }&.dig("text").to_s
      text = text.sub(/\A```(?:json)?\s*/i, "").sub(/```\s*\z/, "").strip
      Array(JSON.parse(text).fetch("picks")).filter_map do |p|
        title = titles[p["id"].to_i - 1]
        title && [ title, p ]
      end
    end

    def user_prompt(titles)
      lines = titles.each_with_index.map do |t, i|
        "#{i + 1}. #{t.title} (#{t.kind == 'movie' ? 'film' : 'series'}, #{t.year}, rated #{t.rating || 'unrated'}, " \
          "#{t.genres.join('/')})\n   #{t.overview.truncate(400)}"
      end
      "#{TASK_MARKER}\nTitles:\n#{lines.join("\n")}"
    end
  end
end
