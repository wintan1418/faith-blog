# frozen_string_literal: true

# One story, job or course a bot brought in. Members see live items in the
# Updates tab; skipped ones are kept briefly so the same link isn't
# reconsidered on every run.
class BotItem < ApplicationRecord
  belongs_to :bot_source
  has_many :likes, as: :likeable, dependent: :destroy

  # pending: waiting for an admin to approve it (Brethreign Screen picks).
  enum :status, { live: 0, hidden: 1, skipped: 2, pending: 3 }

  validates :title, :url, :url_digest, :published_at, presence: true
  validates :url_digest, uniqueness: true
  validates :url, format: { with: %r{\Ahttps://[^\s]+\z}i }

  # The link to the original, only ever an https:// address.
  def safe_url
    url if url.to_s.match?(%r{\Ahttps://[^\s]+\z}i)
  end

  scope :newest, -> { order(published_at: :desc, id: :desc) }

  def self.digest_for(url) = Digest::SHA256.hexdigest(normalize_url(url))

  # Same story, same digest: drop tracking params and #fragments.
  def self.normalize_url(url)
    uri = URI.parse(url.to_s.strip)
    if uri.query
      kept = URI.decode_www_form(uri.query).reject { |k, _| k.start_with?("utm_") || %w[at_medium at_campaign ref cmp].include?(k) }
      uri.query = kept.any? ? URI.encode_www_form(kept) : nil
    end
    uri.fragment = nil
    uri.to_s.downcase.chomp("/")
  rescue URI::InvalidURIError
    url.to_s.strip.downcase
  end

  def bot_info = Bots::Catalog.fetch(bot)
  def topic_label = bot_info.topics[topic]
  def source_name = bot_source.name

  # Shown under the title on job cards: "Acme · Anywhere · $80k".
  def detail_line
    details.values_at("company", "location", "salary").compact_blank.join(" · ").presence
  end

  def visible_to?(_user) = live?

  # Brethreign Screen picks keep their film facts and our notes in details.
  def screen? = bot == "screen"

  # "Film · 2024 · PG-13 · Tyler Perry"
  def screen_meta
    [ details["kind"], details["year"], details["rating"], details["by"] ].compact_blank.join(" · ").presence
  end

  def where_to_watch = details["where"].presence

  # Brethreign Music songs: the artist, a 30-second preview and where to listen.
  def song? = bot == "music" && details["artist"].present?
  def song_meta = [ details["artist"], details["album"].presence, details["year"] ].compact_blank.uniq.join(" · ")
  def preview_url = details["preview_url"].to_s[%r{\Ahttps://[^\s]+\z}]
  def listen_links
    { "Apple Music" => safe_url, "Spotify" => details["spotify_url"], "YouTube" => details["youtube_url"] }
      .select { |_, url| url.to_s.match?(%r{\Ahttps://[^\s]+\z}) }
  end
  def content_notes = details["content_notes"].presence
  def discernment = details["discernment"].presence
end
