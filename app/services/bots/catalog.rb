# frozen_string_literal: true

module Bots
  # The bots behind the Updates tab: who they are, what they cover, and how
  # much each may post in a day so the tab never floods.
  module Catalog
    # reviewed: nothing goes live until an admin approves it (Brethreign Screen).
    # scouted: filled by its own daily scout, not by reading feeds (Music).
    Bot = Data.define(:key, :name, :emoji, :icon, :tagline, :daily_cap, :fresh_for, :topics, :reviewed, :scouted) do
      def initialize(reviewed: false, scouted: false, **rest) = super(reviewed: reviewed, scouted: scouted, **rest)
    end

    NEWS_TOPICS = {
      "world"    => "World",
      "us"       => "United States",
      "nigeria"  => "Nigeria & Africa",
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

    MUSIC_TOPICS = {
      "worship"  => "Worship",
      "classics" => "Classics",
      "gems"     => "Hidden gems",
      "africa"   => "African gospel",
      "learn"    => "Learn music"
    }.freeze

    TECH_TOPICS = {
      "coding"   => "Coding",
      "security" => "Cyber security",
      "ai"       => "AI & data",
      "cloud"    => "Cloud & IT"
    }.freeze

    HEALTH_TOPICS = {
      "everyday" => "Everyday health",
      "mind"     => "Mental health",
      "research" => "News & research"
    }.freeze

    FOOD_TOPICS = {
      "recipes"   => "Healthy recipes",
      "african"   => "African kitchen",
      "nutrition" => "Nutrition"
    }.freeze

    FITNESS_TOPICS = {
      "workouts" => "Workouts",
      "running"  => "Walking & running",
      "research" => "Tips & science"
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
              daily_cap: 50, fresh_for: 30.days, topics: {}),
      Bot.new(key: "music", name: "Brethreign Music", emoji: "🎵", icon: "music",
              tagline: "Gospel and worship songs worth hearing, and free lessons to play them",
              daily_cap: 12, fresh_for: 3650.days, topics: MUSIC_TOPICS, scouted: true),
      Bot.new(key: "tech", name: "Brethreign Tech", emoji: "💻", icon: "laptop",
              tagline: "Free ways to learn coding, cyber security, AI and cloud",
              daily_cap: 20, fresh_for: 14.days, topics: TECH_TOPICS),
      Bot.new(key: "health", name: "Brethreign Health", emoji: "🩺", icon: "stethoscope",
              tagline: "Trusted health news and everyday ways to stay well",
              daily_cap: 20, fresh_for: 10.days, topics: HEALTH_TOPICS),
      Bot.new(key: "food", name: "Brethreign Kitchen", emoji: "🥗", icon: "utensils",
              tagline: "Healthy recipes, African dishes and good nutrition",
              daily_cap: 15, fresh_for: 30.days, topics: FOOD_TOPICS),
      Bot.new(key: "fitness", name: "Brethreign Fitness", emoji: "💪", icon: "dumbbell",
              tagline: "Free workouts, walking and running, and staying strong",
              daily_cap: 15, fresh_for: 14.days, topics: FITNESS_TOPICS)
    ].freeze

    BY_KEY = ALL.index_by(&:key).freeze

    module_function

    def keys = BY_KEY.keys
    def find(key) = BY_KEY[key.to_s]
    def fetch(key) = BY_KEY.fetch(key.to_s)
    # Bots that read feeds every hour (Screen is suggested weekly and reviewed by
    # hand; Music is scouted once a day).
    def feed_keys = ALL.reject { |b| b.reviewed || b.scouted }.map(&:key)
  end
end
