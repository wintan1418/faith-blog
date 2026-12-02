# frozen_string_literal: true

# Wordsmith: a new English word every day (config/wordsmith.yml), posted by
# the Wordsmith page: how to say it, what it means, an example, where it
# comes from, and a short English tip. The word follows the date (from
# START), so a missed run never shifts Christmas off the 25th; the list
# starts again after the last word.
module Wordsmith
  START = Date.new(2026, 12, 3)
  TAG = "Word of the day"

  module_function

  def words = @words ||= YAML.load_file(Rails.root.join("config/wordsmith.yml")).freeze

  def today = Time.current.in_time_zone("Africa/Lagos").to_date

  def word_for(date = today) = words[(date - START).to_i % words.size]

  def posted_on?(date)
    Post.joins(:tags).where(tags: { name: TAG.downcase }).where(created_at: date.in_time_zone("Africa/Lagos").all_day).exists?
  end

  def html(w)
    esc = ->(t) { ERB::Util.html_escape(t.to_s) }
    parts = [
      "<div><strong>#{esc.(w['word'])}</strong> · <em>#{esc.(w['say'])}</em> · #{esc.(w['type'])}</div><div><br></div>",
      "<div><strong>Meaning:</strong> #{esc.(w['meaning'])}</div>",
      "<div><strong>Example:</strong> #{esc.(w['example'])}</div>"
    ]
    parts << "<div><strong>Where it comes from:</strong> #{esc.(w['origin'])}</div>" if w["origin"].present?
    parts << "<div><br></div><div><strong>English tip:</strong> #{esc.(w['tip'])}</div>" if w["tip"].present?
    parts << "<div><br></div><div>Use #{esc.(w['word'].to_s.downcase)} in a sentence in the comments 👇</div>"
    parts.join
  end

  def post!(date = today)
    return if posted_on?(date)
    w = word_for(date)
    BotPages.post!(:words, title: "Word of the day: #{w['word']}", html: html(w), tags: TAG)
  end
end
