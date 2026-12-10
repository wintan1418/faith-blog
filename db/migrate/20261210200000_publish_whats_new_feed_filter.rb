# frozen_string_literal: true

# "What's new" for the feed filter: category chips and "Make your feed yours".
class PublishWhatsNewFeedFilter < ActiveRecord::Migration[8.1]
  TITLE = "New in Brethreign · Choose what you see"
  BODY = <<~TEXT
    ✨ Choose what you see — A new row of categories sits above your feed. Tap People, Faith, News, Sports, Style, Travel and more to see just that.
    👤 Just people — Want only posts from members? Tap People, and the pages and updates step aside.
    📰 News by topic — Tap News, then narrow it to World, Africa, Business, Tech or Politics.
    🎯 Make your feed yours — Tap the tune button, pick the categories you care about and save. Your mix follows you on the web and in the app. [[feed_mix]]
  TEXT

  def up
    execute "INSERT INTO announcements (kind, kicker, title, body, published_at, created_at, updated_at) " \
            "VALUES (0, 'What''s new', #{connection.quote(TITLE)}, #{connection.quote(BODY.strip)}, NOW(), NOW(), NOW())"
  end

  def down
    execute("DELETE FROM announcements WHERE kind = 0 AND title = #{connection.quote(TITLE)}")
  end
end
