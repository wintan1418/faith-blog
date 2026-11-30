# frozen_string_literal: true

module Bots
  # Hand-picked free learning, kept in config/bot_library.yml: music lessons
  # (Brethreign Music, "Learn music") and coding, cyber security, AI and cloud
  # (Brethreign Tech). A few go out each day, in order, so the feed always has
  # something to learn without dumping the whole list at once. When everything
  # has been shared, it starts again from the top.
  module Library
    PATH = Rails.root.join("config/bot_library.yml")

    module_function

    def entries(bot) = YAML.load_file(PATH).fetch(bot.to_s, [])

    # Posts the next `count` unshared entries for a bot, live now.
    def drip(bot, count: 1, at: Time.current)
      list = entries(bot)
      return [] if list.empty?

      shared = BotItem.where(bot: bot.to_s, url_digest: list.map { |e| BotItem.digest_for(e["url"]) }).pluck(:url_digest).to_set
      fresh = list.reject { |e| shared.include?(BotItem.digest_for(e["url"])) }
      if fresh.empty? # round again: forget the oldest shares
        BotItem.where(bot_source: source(bot)).delete_all
        fresh = list
      end
      fresh.first(count).each_with_index.map do |e, i|
        BotItem.create!(bot_source: source(bot), bot: bot.to_s, topic: e["topic"], title: e["title"],
                        summary: e["summary"], url: e["url"], url_digest: BotItem.digest_for(e["url"]),
                        details: { "free" => true, "kind" => e["kind"] }.compact,
                        status: :live, published_at: at - i.minutes)
      end
    end

    def source(bot)
      BotSource.find_or_create_by!(url: "https://brethreign.com/library/#{bot}") do |s|
        s.bot = bot.to_s
        s.name = "Brethreign picks"
        s.format = "curated"
      end
    end
  end
end
