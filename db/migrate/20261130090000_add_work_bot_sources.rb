# Sources for the Work bot (careers, leadership, business): public RSS feeds
# from well-known business schools and outlets. Admins can switch any off at /admin/bots.
class AddWorkBotSources < ActiveRecord::Migration[8.1]
  SOURCES = [
    [ "careers", "Fast Company Work Life", "https://www.fastcompany.com/work-life/rss" ],
    [ "careers", "BBC Worklife", "https://www.bbc.com/worklife/feed.rss" ],
    [ "careers", "MIT Sloan Management Review", "https://sloanreview.mit.edu/feed/" ],
    [ "leadership", "Fast Company Leadership", "https://www.fastcompany.com/leadership/rss" ],
    [ "leadership", "Harvard Business School Working Knowledge", "https://hbswk.hbs.edu/rss/default.aspx" ],
    [ "leadership", "Knowledge at Wharton", "https://knowledge.wharton.upenn.edu/feed/" ],
    [ "leadership", "McKinsey Insights", "https://www.mckinsey.com/insights/rss" ],
    [ "business", "Inc.", "https://www.inc.com/rss/" ],
    [ "business", "Entrepreneur", "https://www.entrepreneur.com/latest.rss" ],
    [ "business", "TechCabal", "https://techcabal.com/feed/" ]
  ].freeze

  def up
    now = Time.current
    rows = SOURCES.map do |topic, name, url|
      { bot: "work", topic: topic, name: name, url: url, format: "rss", active: true, created_at: now, updated_at: now }
    end
    Class.new(ActiveRecord::Base) { self.table_name = "bot_sources" }.insert_all(rows, unique_by: :url)
  end

  def down
    execute "DELETE FROM bot_items WHERE bot_source_id IN (SELECT id FROM bot_sources WHERE bot = 'work')"
    execute "DELETE FROM bot_sources WHERE bot = 'work'"
  end
end
