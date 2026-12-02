# frozen_string_literal: true

# Brethreign Briefing covers the US, Nigeria and the world: Nigerian and US
# desks for the news bot, and Nigerian football for sport.
class AddNigeriaUsNewsSources < ActiveRecord::Migration[8.1]
  SOURCES = [
    [ "news", "nigeria", "Premium Times", "https://www.premiumtimesng.com/feed" ],
    [ "news", "nigeria", "Channels TV", "https://www.channelstv.com/feed/" ],
    [ "news", "nigeria", "Vanguard", "https://www.vanguardngr.com/feed/" ],
    [ "news", "nigeria", "BBC Africa", "https://feeds.bbci.co.uk/news/world/africa/rss.xml" ],
    [ "news", "us", "NPR National", "https://feeds.npr.org/1003/rss.xml" ],
    [ "news", "us", "NYT U.S.", "https://rss.nytimes.com/services/xml/rss/nyt/US.xml" ],
    [ "sports", nil, "Complete Sports (Nigeria)", "https://www.completesports.com/feed/" ]
  ].freeze

  def up
    now = Time.current
    rows = SOURCES.map do |bot, topic, name, url|
      { bot: bot, topic: topic, name: name, url: url, format: "rss", active: true, created_at: now, updated_at: now }
    end
    Class.new(ActiveRecord::Base) { self.table_name = "bot_sources" }.insert_all(rows, unique_by: :url)
  end

  def down
    urls = SOURCES.map(&:last).map { |u| connection.quote(u) }.join(",")
    execute "DELETE FROM bot_items WHERE bot_source_id IN (SELECT id FROM bot_sources WHERE url IN (#{urls}))"
    execute "DELETE FROM bot_sources WHERE url IN (#{urls})"
  end
end
