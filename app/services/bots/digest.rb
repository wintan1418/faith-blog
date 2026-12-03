# frozen_string_literal: true

module Bots
  # Brethreign Briefing and Sports Roundup: the news and sport the bots
  # gathered in the last hours, written up as one post of short bullets
  # (each with a link to its source). The AI picks the stories that matter
  # and writes the bullets; without it, the freshest stories per section and
  # their existing summaries are used.
  class Digest
    TASK_MARKER = "[TASK:BOT_DIGEST]"
    WINDOW = 14.hours
    # Never two digests of one kind within this gap (rounds: morning, 3pm, 7:30pm).
    MIN_GAP = 4.hours
    LAGOS = "Africa/Lagos"

    KINDS = {
      briefing: {
        page: :briefing, tag: "Briefing", bot: "news", kicker: "Brethreign Briefing",
        topics: %w[us nigeria world politics business tech science health],
        per_topic: { "us" => 20, "nigeria" => 22, "world" => 26, "politics" => 12, "business" => 10, "tech" => 10, "science" => 6, "health" => 4 },
        sections: [
          [ "us", "United States" ], [ "nigeria", "Nigeria & Africa" ], [ "world", "Around the world" ], [ "business_tech", "Business, tech and science" ]
        ],
        local: { "us" => %w[us], "nigeria" => %w[nigeria], "world" => %w[world politics], "business_tech" => %w[business tech science] },
        brief: "a news briefing for a global Christian community: the most important stories, told fairly and without taking sides. " \
               "'us' is the United States; 'nigeria' is Nigeria (other African stories may go there too); 'world' is everywhere else " \
               "and major international politics; 'business_tech' is business, technology and science."
      },
      sports: {
        window: 24.hours,
        page: :sports, tag: "Sports Roundup", bot: "sports", topics: [ nil ], per_topic: { nil => 90 }, kicker: "Brethreign Sports",
        sections: [ [ "football", "Football: Premier League, Champions League and more" ], [ "basketball", "Basketball" ], [ "more", "More sport" ] ],
        local: { "football" => [ nil ] }, # then sorted into sections by rule
        brief: "a sports roundup: results, big moments and inspiring stories from football (soccer, including Nigerian and " \
               "African football), basketball and every other sport. 'football' is SOCCER ONLY (Premier League, Champions League, " \
               "AFCON, the Super Eagles...); 'basketball' includes the NBA; 'more' is everything else, INCLUDING American " \
               "football (NFL, college football), cricket, tennis, athletics, F1, rugby, boxing and so on. Aim for a mix of sports. " \
               "Lead with the Premier League and the Champions League (results, standout players, managers), " \
               "then the other big leagues, the Super Eagles and African football. " \
               "Prefer the biggest leagues, results and moments; skip high-school and minor local news. " \
               "You MUST write at least 15 bullets (up to 18), one per story, from as many different sports as you can. " \
               "No transfer rumours, betting or gossip."
      }
    }.freeze

    SYSTEM_PROMPT = <<~PROMPT.freeze
      #{TASK_MARKER}
      You write short digests for Brethreign, a kind social network for people
      of faith in many countries. From the numbered stories, choose the ones
      that matter most and write one bullet each.

      Rules:
      - 5 to 7 bullets per section (fewer only if there aren't enough good
        stories); fill every section that has stories, including business,
        technology and science.
      - One plain, neutral sentence per bullet, at most 200 characters, in your
        own words (no quotes), saying what happened. Facts only, no opinions.
      - Never two bullets about the same story.
      - Leave out gossip, rumours, adverts, betting, graphic violence in detail,
        and anything sexual.
      - "intro": one warm sentence (at most 140 characters) naming the biggest
        story or theme.

      Return ONLY JSON, no prose, no markdown fences:
      {"intro":"...","sections":[{"key":"<section key>","bullets":[{"id":<story number>,"text":"..."}]}]}
    PROMPT

    def self.post!(kind, now: Time.current) = new(kind, now: now).post!

    def initialize(kind, now: Time.current)
      @kind = kind.to_sym
      @spec = KINDS.fetch(@kind)
      @now = now
    end

    def post!
      return if recently_posted?
      items = candidates
      return if items.size < 3

      intro, sections = ai_sections(items) || local_sections(items)
      sections = regroup_sport(sections) if @kind == :sports
      sections = top_up(sections, items)
      sections = sections.select { |_, bullets| bullets.any? }
      return if sections.empty?

      post = BotPages.post!(@spec[:page], title: title, html: html(intro, sections), tags: @spec[:tag])
      attach_pictures(post, sections) if post
      post
    end

    # Stories whose photo never goes on a banner: crime, abuse, death, war,
    # disasters with victims, and anything about children. (The first live
    # briefing carried a news photo the image check flagged; news photos are
    # unpredictable, so the banner only uses safe stories' photos.)
    SENSITIVE = /\b(?:child\w*|kid|kids|girl|girls|boy|boys|minor|minors|teen\w*|baby|babies|infant|student\w*|pupil\w*|school\w*|abuse\w*|abduct\w*|kidnap\w*|rape\w*|sexual\w*|assault\w*|murder\w*|kill\w*|dead|death\w*|die[sd]?|body|bodies|shoot\w*|shot|stab\w*|attack\w*|war|bomb\w*|terror\w*|victim\w*|injur\w*|crash\w*|fire|flood\w*|refugee\w*|famine|starv\w*|albinism|hostage\w*|nude|naked|bikini|lingerie)\b/i

    # One picture: a banner with the title over a safe top story's photo (or
    # the evergreen ground). Pictures are a bonus: a failure never stops the digest.
    def attach_pictures(post, sections)
      items = sections.flat_map { |_, bullets| bullets.map(&:last) }.uniq(&:id)
      safe = items.select { |i| i.image_url.present? && !"#{i.title} #{i.summary}".match?(SENSITIVE) }
      lead = safe.first
      day = @now.in_time_zone(LAGOS).strftime("%A %-d %B")
      banner = DigestArt.banner(kicker: @spec[:kicker], title: title.split(" · ").first, date: day,
                                photo_url: lead&.image_url, lead: lead&.title)
      stamp = @now.in_time_zone(LAGOS).strftime("%Y-%m-%d-%H")
      post.images.attach(io: StringIO.new(banner), filename: "#{@kind}-#{stamp}.jpg", content_type: "image/jpeg")
    rescue StandardError => e
      Rails.logger.warn("[Bots::Digest] #{@kind}: pictures skipped (#{e.class}: #{e.message.to_s.first(120)})")
    end

    def title
      day = @now.in_time_zone(LAGOS).strftime("%A %-d %B")
      hour = @now.in_time_zone(LAGOS).hour
      part = if hour < 12 then "Morning" elsif hour < 17 then "Afternoon" else "Evening" end
      return (part == "Morning" ? "Sports Roundup · #{day}" : "#{part} Sports Roundup · #{day}") if @kind == :sports
      "#{part} briefing · #{day}"
    end

    private

    def last_posted_at
      Post.joins(:tags).where(tags: { name: @spec[:tag].downcase }).maximum(:created_at)
    end

    def recently_posted?
      Post.joins(:tags).where(tags: { name: @spec[:tag].downcase }).where(created_at: (@now - MIN_GAP)..).exists?
    end

    PER_SOURCE = 12 # so one busy outlet can't crowd out the rest

    def candidates
      # Only what's new since this kind's last digest, so the 3pm and 7:30pm rounds never repeat the morning.
      from = [ @now - (@spec[:window] || WINDOW), last_posted_at ].compact.max
      scope = BotItem.live.where(bot: @spec[:bot], published_at: from..@now)
      @spec[:topics].flat_map do |topic|
        pool = scope.where(topic: topic).order(published_at: :desc).limit(400).to_a
        pool.group_by(&:bot_source_id).flat_map { |_, items| items.first(PER_SOURCE) }
            .sort_by { |i| -i.published_at.to_i }.first(@spec[:per_topic][topic])
      end.uniq(&:id)
    end

    # The AI tends to write fewer bullets than asked: fill each section up to
    # MIN_BULLETS with the freshest unused stories that belong there.
    MIN_BULLETS = 5

    def section_of(item)
      return sport_section(item) if @kind == :sports
      @spec[:local].find { |_, topics| topics.include?(item.topic) }&.first
    end

    def top_up(sections, items)
      used = sections.flat_map { |_, b| b.map { |_, i| i.id } }.to_set
      titles = sections.flat_map { |_, b| b.map { |_, i| i.title } }
      sections.map do |key, bullets|
        extra = items.select { |i| used.exclude?(i.id) && section_of(i) == key }.sort_by { |i| -i.published_at.to_i }
        bullets = bullets.dup
        extra.each do |item|
          break if bullets.size >= MIN_BULLETS
          next if Bots::Editor.same_story_as_any?(item.title, titles)
          bullets << [ (item.summary.presence || item.title).to_s.squish.first(240), item ]
          used << item.id
          titles << item.title
        end
        [ key, bullets ]
      end
    end

    BASKETBALL = /\b(?:basketball|NBA|WNBA|NCAA tournament|EuroLeague|March Madness|Final Four|Lakers|Celtics|Warriors|Knicks|Bucks|Nuggets|Thunder|Cavaliers|Heat|Spurs|Mavericks)\b/i
    GRIDIRON = /\b(?:NFL|college football|quarterback|touchdown|Super Bowl|signing day|recruit\w*|gridiron|Clemson|Alabama|Ohio State|Notre Dame|Chiefs|Cowboys|Eagles\s+(?:QB|coach)|Patriots|49ers)\b/i
    SOCCER = /\b(?:soccer|football club|women's football|men's football|Lionesses|World Cup|Euro 20\d\d|Ballon d'Or|USWNT|USMNT|Women's National Team|Men's National Team|W Championship|Concacaf|CONMEBOL|UEFA|FIFA|MLS|NWSL|WSL|Women's Super League|Copa|Premier League|Champions League|Europa League|La Liga|Serie A|Bundesliga|Ligue 1|FA Cup|EFL|AFCON|Super Eagles|Super Falcons|NPFL|World Cup qualif\w*|striker|midfielder|goalkeeper|Arsenal|Chelsea|Liverpool|Man(?:chester)? (?:United|City)|Tottenham|Real Madrid|Barcelona|PSG|Juventus|Bayern|Grimsby|Colchester)\b/i
    SOCCER_SOURCES = /Football|Soccer|Complete Sports|Premier League|Champions League/i

    # Sport, sorted by rule rather than by the AI: the NBA is basketball, the NFL
    # and college football are "more", soccer is football.
    def sport_section(item)
      text = "#{item.title} #{item.summary}"
      return "basketball" if text.match?(BASKETBALL) || item.bot_source&.name.to_s.match?(/NBA/)
      return "more" if text.match?(GRIDIRON)
      return "football" if text.match?(SOCCER) || item.bot_source&.name.to_s.match?(SOCCER_SOURCES)
      # A two-team score in the 50s or more (77-64) is basketball.
      return "basketball" if text.scan(/\b(\d{2,3})-(\d{2,3})\b/).any? { |a, b| a.to_i >= 50 && b.to_i >= 50 }
      "more"
    end

    # Sport is asked for as one list (the AI won't spread it over sections);
    # regroup_sport then sorts it.
    def ai_section_specs = @kind == :sports ? [ [ "all", "All sport" ] ] : @spec[:sections]

    def regroup_sport(sections)
      bullets = sections.flat_map(&:last)
      @spec[:sections].map { |key, _| [ key, bullets.select { |_, item| sport_section(item) == key }.first(7) ] }
    end

    def ai_sections(items)
      return nil if Ai::Moderation::Client.stub?

      raw = Ai::Moderation::Client.call(system: SYSTEM_PROMPT, user: user_prompt(items), max_tokens: 3000, timeout: 90)
      # The client answers with a message ({"content" => [{"type" => "text", "text" => "…"}]}), like the editor reads it.
      text = Array(raw.is_a?(Hash) ? raw["content"] : nil).find { |c| c["type"] == "text" }&.dig("text").to_s
      text = raw.to_s if text.empty? && raw.is_a?(String)
      data = JSON.parse(text[/\{.*\}/m] || "")
      by_id = items.each_with_index.to_h { |item, i| [ i + 1, item ] }
      keys = ai_section_specs.map(&:first)
      limit = @kind == :sports ? 18 : 7
      sections = ai_section_specs.map do |key, _|
        found = Array(data["sections"]).find { |s| s["key"] == key }
        bullets = Array(found && found["bullets"]).filter_map do |b|
          item = by_id[b["id"].to_i]
          text = b["text"].to_s.squish.first(240)
          [ text, item ] if item && text.present?
        end
        [ key, bullets.uniq { |_, item| item.id }.first(limit) ]
      end
      return nil unless keys.any? && sections.sum { |_, b| b.size } >= 3
      [ data["intro"].to_s.squish.first(160).presence, sections ]
    rescue Ai::Moderation::Client::Error, JSON::ParserError, TypeError, NoMethodError => e
      Rails.logger.warn("[Bots::Digest] #{@kind}: AI unavailable, using local picks (#{e.class})")
      nil
    end

    def user_prompt(items)
      lines = items.each_with_index.map do |item, i|
        "#{i + 1}. [#{item.topic || @spec[:bot]} · #{item.bot_source&.name}] #{item.title.squish}" \
          "#{" — #{item.summary.to_s.squish.first(220)}" if item.summary.present?}"
      end
      keys = ai_section_specs.map { |k, label| "#{k} (#{label})" }.join(", ")
      "This is #{@spec[:brief]}\nSection keys: #{keys}.\n\nStories:\n#{lines.join("\n")}"
    end

    # Without the AI: the freshest few per section, never two of the same story.
    def local_sections(items)
      titles = []
      sections = @spec[:sections].map do |key, _|
        topics = @spec[:local][key] || []
        picks = items.select { |i| topics.include?(i.topic) }.sort_by { |i| -i.published_at.to_i }.each_with_object([]) do |item, out|
          next if out.size >= 6 || Bots::Editor.same_story_as_any?(item.title, titles)
          titles << item.title
          out << [ (item.summary.presence || item.title).to_s.squish.first(240), item ]
        end
        [ key, picks ]
      end
      [ nil, sections ]
    end

    def html(intro, sections)
      esc = ->(t) { ERB::Util.html_escape(t) }
      labels = @spec[:sections].to_h
      parts = []
      parts << "<div>#{esc.(intro)}</div><div><br></div>" if intro
      sections.each do |key, bullets|
        parts << "<div><strong>#{esc.(labels[key])}</strong></div><ul>"
        bullets.each do |text, item|
          link = item.safe_url ? %( <a href="#{esc.(item.safe_url)}">#{esc.(item.bot_source&.name || 'Source')}</a>) : ""
          parts << "<li>#{esc.(text)}#{link}</li>"
        end
        parts << "</ul>"
      end
      parts << "<div><br></div><div>More stories in the Updates tab. What caught your eye today?</div>"
      parts.join
    end
  end
end
