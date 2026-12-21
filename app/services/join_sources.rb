# frozen_string_literal: true

# Where new members join from, for Admin → Joins. For each member who joined
# in the period we find the visit they signed up on, then the very first
# visit that browser ever made (same Ahoy visitor), which says where they
# first came from: an invite, Facebook, Google, a shared link, the app…
class JoinSources
  # country: where the member says they live (their profile), else where they
  # connected from. connected_from: the country of the network they signed up on.
  Row = Data.define(:user, :country, :connected_from, :channel, :detail, :platform, :landing, :joined_at)

  PERIODS = { "7" => 7.days, "30" => 30.days, "90" => 90.days, "all" => nil }.freeze
  PLATFORMS = { "web" => "Web", "ios_app" => "iPhone app", "android_app" => "Android app" }.freeze

  SITES = [
    [ /facebook|fb\.com|fb\.me|^m\.facebook/, "Facebook" ],
    [ /instagram/, "Instagram" ],
    [ /linkedin|lnkd\.in/, "LinkedIn" ],
    [ /(^|\.)t\.co$|twitter|(^|\.)x\.com$/, "X (Twitter)" ],
    [ /whatsapp|wa\.me/, "WhatsApp" ],
    [ /tiktok/, "TikTok" ],
    [ /youtube|youtu\.be/, "YouTube" ],
    [ /google\./, "Google search" ],
    [ /bing\.|duckduckgo|yahoo\.|ecosia|brave\.com/, "Other search engines" ],
    [ /apps\.apple\.com/, "App Store page" ],
    [ /play\.google/, "Play Store page" ],
    [ /chatgpt|openai|perplexity|claude\.ai|gemini/, "AI assistants" ]
  ].freeze
  SOURCE_TAGS = { "fb" => "Facebook", "facebook" => "Facebook", "ig" => "Instagram", "instagram" => "Instagram",
                  "li" => "LinkedIn", "linkedin" => "LinkedIn", "wa" => "WhatsApp", "whatsapp" => "WhatsApp",
                  "x" => "X (Twitter)", "twitter" => "X (Twitter)", "tiktok" => "TikTok", "yt" => "YouTube" }.freeze

  def self.call(period: "30") = new(period).rows

  def initialize(period)
    @since = PERIODS.fetch(period.to_s, 30.days)&.ago
  end

  def rows
    users = User.includes(:invited_by, profile: :city).order(created_at: :desc)
    users = users.where(created_at: @since..) if @since
    users = users.to_a
    return [] if users.empty?

    signup = Ahoy::Visit.where(user_id: users.map(&:id)).order(:started_at).to_a.group_by(&:user_id)
                        .transform_values { |vs| vs.find { |v| v.started_at >= vs.first.started_at } }
    tokens = signup.values.filter_map(&:visitor_token).uniq
    first = tokens.any? ? Ahoy::Visit.select("DISTINCT ON (visitor_token) *").where(visitor_token: tokens)
                                     .order(:visitor_token, :started_at).index_by(&:visitor_token) : {}

    users.map do |user|
      sv = signup[user.id]
      fv = (sv && first[sv.visitor_token]) || sv
      channel, detail = channel_for(user, fv, sv)
      network = sv&.country.presence || fv&.country.presence
      Row.new(user: user, country: user.profile&.country_code || network, connected_from: network, channel: channel, detail: detail,
              platform: PLATFORMS.fetch(sv&.platform.to_s, "Web"), landing: path(fv&.landing_page), joined_at: user.created_at)
    end
  end

  # Group rows by an attribute: [[label, count], ...] biggest first.
  def self.tally(rows, &key) = rows.map(&key).map { |k| k.presence || "Unknown" }.tally.sort_by { |k, n| [ -n, k ] }

  private

  def channel_for(user, first, signup)
    return [ "Invited by a member", "@#{user.invited_by.username}" ] if user.invited_by
    return [ "Unknown (no visit recorded)", nil ] unless first

    params = query(first.landing_page)
    tag = (params["utm_source"].presence || first.utm_source.presence || params["ref"].presence || params["source"].presence).to_s.downcase
    domain = first.referring_domain.to_s.downcase.delete_prefix("www.")

    if (name = SOURCE_TAGS[tag]) then return [ name, "tagged link (#{tag})" ] end
    SITES.each { |re, name| return [ name, domain ] if domain.match?(re) }
    return [ "Shared link from a member", "ref=#{params['ref']}" ] if params["ref"].present?
    return [ "#{tag.titleize} (tagged link)", nil ] if tag.present?

    if domain.blank? || domain.end_with?("brethreign.com")
      return [ "iPhone app", "opened the app first" ] if signup&.platform == "ios_app" || first.platform == "ios_app"
      return [ "Android app", "opened the app first" ] if signup&.platform == "android_app" || first.platform == "android_app"

      return [ "Direct or chat app", "typed it, a bookmark, or a link in WhatsApp/Telegram/SMS" ]
    end
    [ "Other website", domain ]
  end

  def query(url)
    Rack::Utils.parse_query(URI.parse(url.to_s).query.to_s)
  rescue URI::InvalidURIError
    {}
  end

  def path(url)
    URI.parse(url.to_s).path.presence
  rescue URI::InvalidURIError
    nil
  end
end
