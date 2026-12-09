# frozen_string_literal: true

require "net/http"
require "resolv"
require "ipaddr"

# "Now listening": a link to a song on Spotify, Apple Music, YouTube or
# Audiomack, shown as a card with the title and artist (no audio plays from
# these services). The details come from the service's own oEmbed endpoint or
# the page's OpenGraph tags, fetched server-side with a short timeout and
# cached. Only those hosts are ever contacted, and only over HTTPS to public
# addresses (no internal or private IPs), so a pasted link can't make the
# server reach anything else.
module SongLink
  HOSTS = {
    "open.spotify.com" => :spotify,
    "music.apple.com" => :apple,
    "www.youtube.com" => :youtube, "youtube.com" => :youtube, "m.youtube.com" => :youtube,
    "music.youtube.com" => :youtube, "youtu.be" => :youtube,
    "audiomack.com" => :audiomack, "www.audiomack.com" => :audiomack
  }.freeze
  LABELS = { spotify: "Spotify", apple: "Apple Music", youtube: "YouTube", audiomack: "Audiomack" }.freeze
  OEMBED = {
    spotify: "https://open.spotify.com/oembed?url=%s",
    youtube: "https://www.youtube.com/oembed?format=json&url=%s"
  }.freeze
  TIMEOUT = 4
  MAX_BYTES = 400_000
  CACHE_FOR = 7.days

  Info = Data.define(:url, :service, :title, :artist) do
    def label = LABELS[service]
  end

  class Invalid < StandardError; end

  YOUTUBE_ID = /\A[A-Za-z0-9_-]{11}\z/
  MAX_START = 3 * 60 * 60

  module_function

  # The 11-character video id of a YouTube link, or nil.
  def youtube_id(url)
    uri = URI.parse(url.to_s)
    return nil unless uri.host && HOSTS[uri.host.downcase] == :youtube

    query = URI.decode_www_form(uri.query.to_s).to_h
    id = if uri.host.downcase == "youtu.be" then uri.path.delete_prefix("/").split("/").first
    elsif (m = uri.path.match(%r{\A/(?:shorts|embed|live)/([^/?#]+)})) then m[1]
    else query["v"]
    end
    id if id.to_s.match?(YOUTUBE_ID)
  rescue URI::InvalidURIError, ArgumentError
    nil
  end

  # Seconds from "t=90", "t=1m30s", "t=1h2m3s", "start=95" or "?t=01:30" in a link.
  def start_from(url)
    uri = URI.parse(url.to_s)
    params = URI.decode_www_form(uri.query.to_s).to_h
    params.merge!(URI.decode_www_form(uri.fragment.to_s).to_h) if uri.fragment.to_s.include?("=")
    parse_time(params["t"] || params["start"])
  rescue URI::InvalidURIError, ArgumentError
    nil
  end

  # "90", "90s", "1m30s", "1h2m3s", "1:30", "01:02:03" → seconds (nil if not a time).
  def parse_time(raw)
    value = raw.to_s.strip.downcase
    return nil if value.empty?

    seconds =
      if value.match?(/\A\d+\z/) then value.to_i
      elsif (m = value.match(/\A(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?\z/)) && m.captures.any?
        m[1].to_i * 3600 + m[2].to_i * 60 + m[3].to_i
      elsif value.match?(/\A\d{1,2}(?::\d{1,2}){1,2}\z/)
        value.split(":").map(&:to_i).reduce(0) { |sum, part| sum * 60 + part }
      end
    seconds&.clamp(0, MAX_START)
  end

  # The tidy https URL for an allowed service, or raises Invalid.
  def normalize(raw)
    uri = URI.parse(raw.to_s.strip)
    raise Invalid unless uri.is_a?(URI::HTTPS) && uri.host && HOSTS.key?(uri.host.downcase)
    raise Invalid if uri.userinfo || (uri.port && uri.port != 443)

    uri.fragment = nil
    uri.to_s.first(500)
  rescue URI::InvalidURIError
    raise Invalid
  end

  def service_for(url) = HOSTS[URI.parse(url).host.downcase]

  # Title and artist for a song link (cached). Never raises for network
  # trouble: the card then just says "Listen on Spotify".
  def lookup(raw)
    url = normalize(raw)
    service = service_for(url)
    title, artist = Rails.cache.fetch([ "song-link/v1", url ], expires_in: CACHE_FOR) { fetch_details(url, service) || [ nil, nil ] }
    Info.new(url: url, service: service, title: title.to_s.squish.first(120).presence, artist: artist.to_s.squish.first(120).presence)
  end

  def fetch_details(url, service)
    if (template = OEMBED[service])
      json = JSON.parse(get(format(template, CGI.escape(url))))
      return [ json["title"], json["author_name"] ]
    end
    og(get(url))
  rescue StandardError => e
    Rails.logger.info("[SongLink] #{service} lookup failed: #{e.class}: #{e.message.to_s.first(120)}")
    nil
  end

  # OpenGraph title, split "Song - Artist" / "Song by Artist" where the page does that.
  def og(html)
    doc = Nokogiri::HTML(html)
    title = doc.at('meta[property="og:title"]')&.[]("content") || doc.at("title")&.text
    artist = doc.at('meta[name="music:musician_description"]')&.[]("content") ||
             doc.at('meta[property="music:musician"]')&.[]("content")
    if artist.blank? && title.to_s =~ /\A(.+?)\s+(?:by|-|–)\s+(.+?)(?:\s+on\s+Apple Music| \| Audiomack)?\z/
      title, artist = Regexp.last_match(1), Regexp.last_match(2)
    end
    artist = nil if artist.to_s.start_with?("http")
    [ title, artist ]
  end

  # One HTTPS GET to an allowed host that resolves to a public address,
  # following at most two redirects that stay on allowed hosts.
  def get(url, redirects: 2)
    uri = URI.parse(url)
    raise Invalid unless uri.is_a?(URI::HTTPS) && HOSTS.key?(uri.host.downcase)

    address = public_address!(uri.host)
    http = Net::HTTP.new(uri.host, 443)
    http.use_ssl = true
    http.ipaddr = address
    http.open_timeout = TIMEOUT
    http.read_timeout = TIMEOUT
    http.write_timeout = TIMEOUT
    request = Net::HTTP::Get.new(uri.request_uri, "User-Agent" => "BrethreignBot/1.0 (+https://brethreign.com)", "Accept" => "text/html,application/json")
    body = +""
    response = http.request(request) do |res|
      if res.is_a?(Net::HTTPSuccess)
        res.read_body { |chunk| body << chunk; raise Invalid, "too large" if body.bytesize > MAX_BYTES }
      end
    end
    if response.is_a?(Net::HTTPRedirection) && redirects.positive?
      return get(URI.join(url, response["location"].to_s).to_s, redirects: redirects - 1)
    end
    raise Invalid, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    body
  end

  PRIVATE = %w[0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16
               ::1/128 fc00::/7 fe80::/10 ::ffff:0:0/96].map { |r| IPAddr.new(r) }.freeze

  def private_ip?(ip)
    addr = IPAddr.new(ip.to_s)
    PRIVATE.any? { |range| range.family == addr.family && range.include?(addr) }
  rescue IPAddr::InvalidAddressError
    true
  end

  def public_address!(host)
    addresses = Resolv.getaddresses(host)
    raise Invalid, "no address" if addresses.empty?
    raise Invalid, "private address" if addresses.any? { |ip| private_ip?(ip) }

    addresses.first
  end
end
