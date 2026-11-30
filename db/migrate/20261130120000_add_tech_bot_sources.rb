# Brethreign Tech reads a few learning feeds; freeCodeCamp moves over from Learn.
class AddTechBotSources < ActiveRecord::Migration[8.1]
  SOURCES = [
    [ "tech", "coding", "DEV Community (beginners)", "https://dev.to/feed/tag/beginners" ],
    [ "tech", "coding", "Real Python", "https://realpython.com/atom.xml" ],
    [ "tech", "coding", "GitHub Blog (developer skills)", "https://github.blog/developer-skills/feed/" ]
  ].freeze
  FREECODECAMP = "https://www.freecodecamp.org/news/rss/"

  def up
    now = Time.current
    rows = SOURCES.map do |bot, topic, name, url|
      { bot: bot, topic: topic, name: name, url: url, format: "rss", active: true, created_at: now, updated_at: now }
    end
    Class.new(ActiveRecord::Base) { self.table_name = "bot_sources" }.insert_all(rows, unique_by: :url)
    execute "UPDATE bot_sources SET bot = 'tech', topic = 'coding' WHERE url = #{connection.quote(FREECODECAMP)}"
  end

  def down
    execute "UPDATE bot_sources SET bot = 'courses', topic = NULL WHERE url = #{connection.quote(FREECODECAMP)}"
    urls = SOURCES.map(&:last).map { |u| connection.quote(u) }.join(",")
    execute "DELETE FROM bot_items WHERE bot_source_id IN (SELECT id FROM bot_sources WHERE url IN (#{urls}))"
    execute "DELETE FROM bot_sources WHERE url IN (#{urls})"
  end
end
