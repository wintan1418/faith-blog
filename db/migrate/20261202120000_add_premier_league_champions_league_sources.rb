# frozen_string_literal: true

# Sports Roundup leads with the Premier League and the Champions League.
class AddPremierLeagueChampionsLeagueSources < ActiveRecord::Migration[8.1]
  SOURCES = [
    [ "Sky Sports Premier League", "https://www.skysports.com/rss/11661" ],
    [ "Sky Sports Champions League", "https://www.skysports.com/rss/11945" ],
    [ "BBC Premier League", "https://feeds.bbci.co.uk/sport/football/premier-league/rss.xml" ],
    [ "BBC European Football", "https://feeds.bbci.co.uk/sport/football/european/rss.xml" ]
  ].freeze

  def up
    now = Time.current
    rows = SOURCES.map do |name, url|
      { bot: "sports", topic: nil, name: name, url: url, format: "rss", active: true, created_at: now, updated_at: now }
    end
    Class.new(ActiveRecord::Base) { self.table_name = "bot_sources" }.insert_all(rows, unique_by: :url)
  end

  def down
    urls = SOURCES.map(&:last).map { |u| connection.quote(u) }.join(",")
    execute "DELETE FROM bot_items WHERE bot_source_id IN (SELECT id FROM bot_sources WHERE url IN (#{urls}))"
    execute "DELETE FROM bot_sources WHERE url IN (#{urls})"
  end
end
