# frozen_string_literal: true

require "test_helper"

# Brethreign Health, Kitchen and Fitness: trusted feeds plus one hand-picked
# guide a day each.
class HealthFoodFitnessBotsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @member = User.create!(username: "well_member", email: "well-member@example.com", password: SecureRandom.base58(16))
  end

  test "each bot has guides with its own topics and https links" do
    { "health" => Bots::Catalog::HEALTH_TOPICS, "food" => Bots::Catalog::FOOD_TOPICS, "fitness" => Bots::Catalog::FITNESS_TOPICS }.each do |bot, topics|
      entries = Bots::Library.entries(bot)
      assert entries.size >= 8, bot
      assert entries.all? { |e| topics.key?(e["topic"]) && e["url"].start_with?("https://") }, bot
      assert_includes Bots::Catalog.feed_keys, bot
      assert Bots::Editor::BEATS.key?(bot), bot
    end
  end

  test "the daily job shares one guide from each, and the cards say the right things" do
    Bots::MusicScout.stub(:call, []) { DailyPicksJob.perform_now(lessons: 0, tech: 0) }
    %w[health food fitness].each { |bot| assert_equal 1, BotItem.live.where(bot: bot).count, bot }

    sign_in @member
    get feed_updates_path(bot: "health")
    assert_select ".fc-bot-title", text: Bots::Library.entries("health").first["title"]
    assert_select ".fc-bot-safety", text: /not medical advice/

    get feed_updates_path(bot: "fitness")
    assert_select ".fc-bot-read", text: /Start moving/
    assert_select ".fc-bot-filters.is-topics a", text: "Walking & running"

    get feed_updates_path(bot: "food")
    assert_select ".fc-bot-title", text: "The Healthy Eating Plate"
    assert_select ".fc-bot-read", text: /Read more/
  end

  test "shopping posts never get in on the wellbeing beats, even without the AI" do
    c = Struct.new(:title, :text)
    editor = Bots::Editor.allocate
    editor.instance_variable_set(:@bot, "fitness")
    assert editor.send(:unfit?, c.new("The 6 Best Protein Powders for Women", ""))
    assert editor.send(:unfit?, c.new("Score Gear on Sale for Cyber Monday", ""))
    assert_not editor.send(:unfit?, c.new("A 15-Minute Mobility Workout for Runners", ""))
  end
end
