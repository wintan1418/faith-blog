# frozen_string_literal: true

# The built-in soundtracks for statuses (config/status_tracks.yml): original
# instrumental loops Brethreign owns, served from public/status-tracks.
class StatusTrack
  Track = Data.define(:key, :title, :mood, :seconds) do
    def url = "/status-tracks/#{key}.mp3"
    def as_json(*) = { key: key, title: title, mood: mood, seconds: seconds, url: url }
  end

  MOODS = %w[Calm Worship Joy Focus Hope Lo-fi].freeze

  def self.all
    @all ||= YAML.load_file(Rails.root.join("config/status_tracks.yml")).fetch("tracks").map do |t|
      Track.new(key: t["key"], title: t["title"], mood: t["mood"], seconds: t["seconds"].to_f)
    end.freeze
  end

  def self.find(key) = all.find { |t| t.key == key.to_s }
  def self.keys = all.map(&:key)
end
