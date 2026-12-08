# frozen_string_literal: true

# Numbers for Admin → Dashboard over a chosen period (7, 30 or 90 days, Lagos time),
# each compared with the period before it.
class AdminDashboardStats
  TZ = "Africa/Lagos"
  RANGES = [ 7, 30, 90 ].freeze
  OWN_DOMAINS = %w[brethreign.com www.brethreign.com].freeze

  # Referrers that are the same place under different hostnames.
  SOURCE_ALIASES = {
    /(^|\.)facebook\.com$|^fb\.me$/ => "Facebook",
    /(^|\.)instagram\.com$/ => "Instagram",
    /(^|\.)whatsapp\.(com|net)$|^wa\.me$/ => "WhatsApp",
    /(^|\.)google\.[a-z.]+$|^com\.google\./ => "Google",
    /(^|\.)bing\.com$/ => "Bing",
    /(^|\.)linkedin\.com$|^lnkd\.in$/ => "LinkedIn",
    /(^|\.)(x|twitter)\.com$|^t\.co$/ => "X",
    /(^|\.)youtube\.com$|^youtu\.be$/ => "YouTube",
    /(^|\.)tiktok\.com$/ => "TikTok"
  }.freeze

  Kpi = Struct.new(:label, :value, :previous, :note, keyword_init: true) do
    def change
      return nil if previous.nil? || previous.zero?

      ((value - previous) * 100.0 / previous).round
    end
  end

  attr_reader :days, :from, :to, :prev_from

  def initialize(days)
    @days = RANGES.include?(days.to_i) ? days.to_i : 30
    @to = Time.current
    @from = @to.in_time_zone(TZ).beginning_of_day - (@days - 1).days
    @prev_from = @from - @days.days
  end

  def period = from..to
  def previous_period = prev_from...from
  def dates = (0...days).map { |i| (from + i.days).to_date }

  # ── Members: all-time totals (not limited to the chosen period) ───

  def members_total = User.count

  def members_overview
    now = Time.current.in_time_zone(TZ)
    total = members_total
    active7 = User.where(last_seen_at: 7.days.ago..).count
    active30 = User.where(last_seen_at: 30.days.ago..).count
    pct = ->(n) { total.zero? ? 0 : (n * 100.0 / total).round }
    [
      [ "Joined today", User.where(created_at: now.beginning_of_day..).count, nil ],
      [ "Joined this week", User.where(created_at: now.beginning_of_week..).count, "since Monday" ],
      [ "Joined this month", User.where(created_at: now.beginning_of_month..).count, now.strftime("since 1 %b") ],
      [ "Active in 7 days", active7, "#{pct.(active7)}% of members" ],
      [ "Active in 30 days", active30, "#{pct.(active30)}% of members" ],
      [ "On the Android app", app_users, "#{pct.(app_users)}% of members" ],
      [ "Can be emailed", Broadcast.eligible_user_count, "email updates switched on" ],
      [ "Professional profiles", professional_profiles, "have a headline" ]
    ]
  end

  # Running total of members at the end of each of the last 26 weeks.
  def members_growth(weeks = 26)
    start = Time.current.in_time_zone(TZ).beginning_of_week - (weeks - 1).weeks
    before = User.where(created_at: ...start).count
    per_week = User.where(created_at: start..).group(Arel.sql("date_trunc('week', users.created_at AT TIME ZONE 'UTC' AT TIME ZONE '#{TZ}')::date")).count
    running = before
    (0...weeks).map do |i|
      week = (start + i.weeks).to_date
      running += per_week[week] || 0
      [ week, running ]
    end
  end

  def members_by_signup
    google = User.where.not(provider: [ nil, "" ]).count
    [ [ "Email and password", members_total - google ], [ "Google", google ] ]
  end

  # Each member's most recent country, from their visits.
  def member_countries(limit = 8)
    latest = Ahoy::Visit.where.not(user_id: nil).where.not(country: [ nil, "" ])
                        .select("DISTINCT ON (user_id) user_id, country").order(:user_id, started_at: :desc)
    rows = Ahoy::Visit.from(latest, :ahoy_visits).group(:country).count
    known = rows.values.sum
    list = top(rows, limit).map { |code, n| [ self.class.country_label(code), n ] }
    unknown = members_total - known
    unknown.positive? ? list + [ [ "Not known yet", unknown ] ] : list
  end

  # ── All time ──────────────────────────────────────────────────────

  AllTime = Data.define(:label, :value, :note)

  def all_time
    [
      AllTime.new(label: "Visits", value: Ahoy::Visit.count, note: "since #{first_visit_at&.in_time_zone('Africa/Lagos')&.strftime('%-d %b %Y') || 'tracking began'}, search engines included"),
      AllTime.new(label: "Pages viewed", value: Ahoy::Event.where(name: "$view").count, note: "on the site and in the apps"),
      AllTime.new(label: "Members", value: User.count, note: "accounts created"),
      AllTime.new(label: "Breaths", value: Post.published.count, note: "posts and threads"),
      AllTime.new(label: "Conversations", value: Comment.count + Message.count, note: "comments and chat messages"),
      AllTime.new(label: "Reactions", value: Like.count, note: "likes and reactions"),
      AllTime.new(label: "Prayed along", value: PrayerIntercession.count, note: "times someone prayed for another")
    ]
  end

  # ── Headline numbers ──────────────────────────────────────────────

  def kpis
    [
      Kpi.new(label: "Visitors", value: all_visitors(period), previous: tracked_before?(prev_from) ? all_visitors(previous_period) : nil,
              note: visitors_note),
      Kpi.new(label: "New members", value: User.where(created_at: period).count, previous: User.where(created_at: previous_period).count, note: "#{User.count} members in total"),
      Kpi.new(label: "Active members", value: User.where(last_seen_at: 7.days.ago..).count, previous: nil, note: "seen in the last 7 days · #{User.where(last_seen_at: Time.current.beginning_of_day..).count} today"),
      Kpi.new(label: "Breaths", value: Post.where(created_at: period).count, previous: Post.where(created_at: previous_period).count, note: "posts and threads"),
      Kpi.new(label: "Prayers", value: prayers(period), previous: prayers(previous_period), note: "#{PrayerIntercession.where(created_at: period).count} times someone prayed along"),
      Kpi.new(label: "Conversations", value: talk(period), previous: talk(previous_period), note: "comments and chat messages")
    ]
  end

  # ── Daily series ──────────────────────────────────────────────────

  def visitors_by_day = fill(people_visits(period).group(day_sql("ahoy_visits", "started_at")).distinct.count(:visitor_token))
  def page_views_by_day = daily(Ahoy::Event.where(name: "$view"), :time)
  def signups_by_day = daily(User.all)

  def activity_series
    [
      [ "Breaths", daily(Post.all) ],
      [ "Comments", daily(Comment.all) ],
      [ "Chat messages", daily(Message.all) ],
      [ "Prayed along", daily(PrayerIntercession.all) ]
    ]
  end

  # ── Traffic ───────────────────────────────────────────────────────

  def page_views = Ahoy::Event.where(name: "$view", time: period).count

  def sources
    rows = people_visits(period).group(:utm_source, :referring_domain).count
    tally = Hash.new(0)
    rows.each { |(utm, domain), n| tally[source_name(utm, domain)] += n }
    top(tally)
  end

  def landing_pages
    rows = people_visits(period).where.not(landing_page: nil).group(:landing_page).order(count_all: :desc).limit(300).count
    tally = Hash.new(0)
    rows.each { |url, n| tally[url_path(url)] += n }
    top(tally)
  end

  def top_pages
    top(Ahoy::Event.where(name: "$view", time: period).group(Arel.sql("properties->>'path'")).order(count_all: :desc).limit(8).count)
  end

  def countries
    top(people_visits(period).group(Arel.sql("COALESCE(country, '??')")).count)
  end

  def devices
    rows = people_visits(period).group(:platform, :device_type).count
    tally = Hash.new(0)
    rows.each do |(platform, device), n|
      label = case platform
      when "android_app" then "Android app"
      when "ios_app" then "iPhone app"
      else device == "Desktop" ? "Web on a computer" : "Web on a phone or tablet"
      end
      tally[label] += n
    end
    top(tally)
  end

  # ── Members ───────────────────────────────────────────────────────

  # Of the people who joined in this period, how many took each next step.
  def funnel
    joined = User.where(created_at: period)
    ids = joined.ids
    return [] if ids.empty?

    with_photo = ActiveStorage::Attachment.where(record_type: "Profile", name: "avatar")
                                          .where(record_id: Profile.where(user_id: ids).select(:id)).distinct.count(:record_id)
    posted = Post.where(user_id: ids).distinct.count(:user_id)
    connected = ConnectionRequest.accepted.where(sender_id: ids).pluck(:sender_id)
                                 .concat(ConnectionRequest.accepted.where(receiver_id: ids).pluck(:receiver_id)).uniq.size
    [ [ "Joined", ids.size ], [ "Added a photo", with_photo ], [ "Shared a breath", posted ], [ "Made a connection", connected ] ]
  end

  # The getting-started list on the feed: how many members have done each
  # step, for everyone and for those who joined in this period. Shows where
  # new members stop.
  def onboarding(members)
    total = members.count
    {
      total: total,
      steps: OnboardingChecklist.step_counts(members),
      all_done: total.zero? ? 0 : OnboardingChecklist.all_steps_count(members)
    }
  end

  def onboarding_all = onboarding(User.all)
  def onboarding_new = onboarding(User.where(created_at: period))
  def onboarding_hidden = User.where.not(onboarding_dismissed_at: nil).where(onboarding_completed_at: nil).count
  def tour_taken = User.where.not(tour_completed_at: nil).count

  # Daily Bible: who read today (each member's own date; Lagos "today" is close
  # enough for a headline), live streaks, and how many keep the reminder on.
  def daily_bible
    today = Time.current.in_time_zone(TZ).to_date
    week = BibleReadingDay.where(read_on: (today - 6)..today)
    [
      [ "Read today", BibleReadingDay.where(read_on: today).count, nil ],
      [ "Read this week", week.distinct.count(:user_id), "different members, last 7 days" ],
      [ "Active streaks", BibleHabit.where(last_read_on: (today - 1)..).where(current_streak: 2..).count, "2+ days in a row, still going" ],
      [ "Longest streak", BibleHabit.maximum(:longest_streak).to_i, "days" ],
      [ "Reminders on", BibleHabit.where(reminder_enabled: true).count, "of #{BibleHabit.count} readers set up" ]
    ]
  end

  def app_users = User.where.not(android_app_version: nil).count
  def professional_profiles = Profile.where.not(headline: [ nil, "" ]).count

  def top_rooms
    counts = Post.where(created_at: period).where.not(room_id: nil).group(:room_id).order(count_all: :desc).limit(5).count
    rooms = Room.where(id: counts.keys).index_by(&:id)
    counts.filter_map { |id, n| [ rooms[id], n ] if rooms[id] }
  end

  def top_members
    counts = Post.where(created_at: period).group(:user_id).order(count_all: :desc).limit(5).count
    users = User.includes(profile: { avatar_attachment: :blob }).where(id: counts.keys).index_by(&:id)
    counts.filter_map { |id, n| [ users[id], n ] if users[id] }
  end

  def recent_members = User.includes(profile: { avatar_attachment: :blob }).order(created_at: :desc).limit(6)

  # ── Online now (live; ignores the chosen period) ──────────────────
  # Admin counts and lists everyone, including members who hide their online
  # status from other members (Settings → Privacy).

  ONLINE_LIST_LIMIT = 60

  def online_now = User.active.online.count
  def active_last_15_minutes = User.active.where(last_seen_at: 15.minutes.ago..).count
  def active_today = User.active.where(last_seen_at: Time.current.in_time_zone(TZ).beginning_of_day..).count

  def online_members
    User.active.online.includes(profile: { avatar_attachment: :blob })
        .order(last_seen_at: :desc).limit(ONLINE_LIST_LIMIT)
  end

  # ── Safety ────────────────────────────────────────────────────────

  def safety
    [
      [ "Reports to review", Report.pending.count, Rails.application.routes.url_helpers.admin_reports_path ],
      [ "AI moderation queue", AiModerationReview.where(status: %i[pending flagged]).count, Rails.application.routes.url_helpers.admin_moderation_reviews_path ],
      [ "Breaths held for review", Post.moderation_pending_review.count, Rails.application.routes.url_helpers.admin_posts_path ],
      [ "Resources to approve", Resource.pending.count, Rails.application.routes.url_helpers.admin_resources_path ],
      [ "Chat messages removed", Message.where(removed_at: period).count, nil ]
    ]
  end

  # "NG" → "🇳🇬 Nigeria"
  def self.country_label(code)
    return "Unknown" if code.blank? || code == "??"

    flag = code.upcase.chars.map { |c| (c.ord + 127_397).chr(Encoding::UTF_8) }.join
    "#{flag} #{COUNTRY_NAMES.fetch(code.upcase, code.upcase)}"
  end

  COUNTRY_NAMES = {
    "NG" => "Nigeria", "GH" => "Ghana", "KE" => "Kenya", "ZA" => "South Africa", "US" => "United States",
    "GB" => "United Kingdom", "CA" => "Canada", "IE" => "Ireland", "DE" => "Germany", "FR" => "France",
    "NL" => "Netherlands", "NP" => "Nepal", "ES" => "Spain", "ID" => "Indonesia", "IT" => "Italy", "PT" => "Portugal",
    "SA" => "Saudi Arabia", "QA" => "Qatar", "EG" => "Egypt", "ET" => "Ethiopia", "SN" => "Senegal", "CI" => "Côte d'Ivoire",
    "BJ" => "Benin", "TG" => "Togo", "MX" => "Mexico", "JM" => "Jamaica", "NZ" => "New Zealand", "SE" => "Sweden", "NO" => "Norway", "IN" => "India", "AE" => "UAE", "AU" => "Australia", "BR" => "Brazil",
    "PH" => "Philippines", "KR" => "South Korea", "CN" => "China", "UG" => "Uganda", "RW" => "Rwanda",
    "CM" => "Cameroon", "TZ" => "Tanzania", "ZM" => "Zambia", "ZW" => "Zimbabwe", "SG" => "Singapore"
  }.freeze

  private

  # Real people, not crawlers: a visit counts when the person is signed in or
  # looked at two or more pages. Search and AI crawlers read one Bible verse
  # page per visit (tens of thousands a day), which made "Visitors" meaningless.
  HUMAN_VISIT_SQL = <<~SQL.squish.freeze
    ahoy_visits.user_id IS NOT NULL OR
    (SELECT COUNT(*) FROM ahoy_events e WHERE e.visit_id = ahoy_visits.id AND e.name = '$view') >= 2
  SQL

  def people_visits(range) = Ahoy::Visit.where(started_at: range).where(HUMAN_VISIT_SQL)
  def visitors(range) = people_visits(range).distinct.count(:visitor_token)

  # Everyone who reached the site or app, search engines and crawlers included.
  def all_visitors(range) = Ahoy::Visit.where(started_at: range).distinct.count(:visitor_token)

  def visitors_note
    note = "includes search engines and crawlers · #{ActiveSupport::NumberHelper.number_to_delimited(visitors(period))} people browsing"
    tracking_from = first_visit_at
    note += " · counting since #{tracking_from.in_time_zone('Africa/Lagos').strftime('%-d %b')}" if tracking_from && tracking_from > prev_from
    note
  end

  # The previous period only compares fairly once tracking had started by then.
  def tracked_before?(time) = (first = first_visit_at).present? && first <= time
  def first_visit_at = (@first_visit_at ||= [ Ahoy::Visit.minimum(:started_at) ]).first
  def prayers(range) = Post.where(created_at: range).where.not(prayer_status: :not_a_prayer).count
  def talk(range) = Comment.where(created_at: range).count + Message.where(created_at: range).count

  # Day (Lagos time) of a timestamp, for the columns the charts use. Fixed SQL, no outside input.
  DAY_SQL = %w[ahoy_visits.started_at ahoy_events.time users.created_at posts.created_at comments.created_at
               messages.created_at prayer_intercessions.created_at].to_h do |col|
    [ col, Arel.sql("DATE(#{col} AT TIME ZONE 'UTC' AT TIME ZONE 'Africa/Lagos')") ]
  end.freeze

  def day_sql(table, column) = DAY_SQL.fetch("#{table}.#{column}")

  def daily(scope, column = :created_at)
    fill(scope.where(column => period).group(day_sql(scope.table_name, column)).count)
  end

  def fill(counts) = dates.map { |d| [ d, counts[d] || 0 ] }

  def top(tally, limit = 8) = tally.sort_by { |_, n| -n }.first(limit)

  def source_name(utm, domain)
    if utm.present?
      key = utm.to_s.strip.downcase
      return SOURCE_ALIASES.values.find { |name| name.downcase == key } || key.capitalize
    end

    host = domain.to_s.downcase.delete_prefix("www.").delete_prefix("m.").delete_prefix("l.").delete_prefix("lm.")
    return "Direct or app" if host.blank? || OWN_DOMAINS.include?(host) || OWN_DOMAINS.include?("www.#{host}")

    SOURCE_ALIASES.each { |pattern, name| return name if host.match?(pattern) }
    host
  end

  def url_path(url)
    URI.parse(url.to_s).path.presence || "/"
  rescue URI::InvalidURIError
    url.to_s.split("?").first
  end

  # The traffic numbers scan every visit and page view (150k+ rows), which
  # made Admin → Dashboard take ~2.6s to open. They describe days and weeks,
  # so they're kept for 5 minutes per period; "online now" and the member
  # lists stay live.
  CACHED_FOR = 5.minutes
  module CachedSections
    %i[member_countries all_time kpis visitors_by_day page_views_by_day page_views
       sources landing_pages top_pages countries devices].each do |name|
      define_method(name) do |*args|
        Rails.cache.fetch([ "admin-dashboard/v1", name, days, *args ], expires_in: CACHED_FOR) { super(*args) }
      end
    end
  end
  prepend CachedSections
end
