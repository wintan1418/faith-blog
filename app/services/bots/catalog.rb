# frozen_string_literal: true

module Bots
  # The bots behind the Updates tab: who they are, what they cover, and how
  # much each may post in a day so the tab never floods.
  module Catalog
    # reviewed: nothing goes live until an admin approves it (Brethreign Screen).
    Bot = Data.define(:key, :name, :emoji, :icon, :tagline, :daily_cap, :fresh_for, :topics, :reviewed) do
      def initialize(reviewed: false, **rest) = super(reviewed: reviewed, **rest)
    end

    NEWS_TOPICS = {
      "world"    => "World",
      "politics" => "Politics",
      "tech"     => "Tech & AI",
      "science"  => "Science & discoveries",
      "health"   => "Health",
      "business" => "Business",
      "food"     => "Food",
      "faith"    => "Faith"
    }.freeze

    WORK_TOPICS = {
      "careers"    => "Careers & workplace",
      "leadership" => "Leadership",
      "business"   => "Startups & business"
    }.freeze

    SCREEN_TOPICS = {
      "faith"       => "Faith",
      "everyday"    => "Everyday",
      "discernment" => "Discernment"
    }.freeze

    ALL = [
      Bot.new(key: "news", name: "Brethreign News", emoji: "📰", icon: "newspaper",
              tagline: "The day's stories from around the world",
              daily_cap: 300, fresh_for: 2.days, topics: NEWS_TOPICS),
      Bot.new(key: "sports", name: "Brethreign Sports", emoji: "🏆", icon: "trophy",
              tagline: "Results and big moments across sport",
              daily_cap: 100, fresh_for: 2.days, topics: {}),
      Bot.new(key: "jobs", name: "Brethreign Jobs", emoji: "💼", icon: "briefcase",
              tagline: "Remote jobs open to people anywhere",
              daily_cap: 100, fresh_for: 14.days, topics: {}),
      Bot.new(key: "work", name: "Brethreign Work", emoji: "📈", icon: "briefcase",
              tagline: "Careers, leadership and the world of work",
              daily_cap: 40, fresh_for: 4.days, topics: WORK_TOPICS),
      Bot.new(key: "screen", name: "Brethreign Screen", emoji: "🎬", icon: "film",
              tagline: "Films and series worth watching, picked and checked by the team",
              daily_cap: 10, fresh_for: 3650.days, topics: SCREEN_TOPICS, reviewed: true),
      Bot.new(key: "courses", name: "Brethreign Learn", emoji: "🎓", icon: "graduationcap",
              tagline: "Free courses, scholarships and fellowships",
              daily_cap: 50, fresh_for: 30.days, topics: {})
    ].freeze

    BY_KEY = ALL.index_by(&:key).freeze

    module_function

    def keys = BY_KEY.keys
    def find(key) = BY_KEY[key.to_s]
    def fetch(key) = BY_KEY.fetch(key.to_s)
    # Bots that read feeds every hour (Brethreign Screen is suggested weekly and reviewed by hand).
    def feed_keys = ALL.reject(&:reviewed).map(&:key)
  end
end
