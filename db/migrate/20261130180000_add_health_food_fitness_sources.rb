# Feeds for Brethreign Health, Kitchen and Fitness.
class AddHealthFoodFitnessSources < ActiveRecord::Migration[8.1]
  SOURCES = [
    [ "health", "everyday", "The Conversation (Health)", "https://theconversation.com/global/health/articles.atom" ],
    [ "health", "everyday", "MedlinePlus", "https://medlineplus.gov/feeds/whatsnew.xml" ],
    [ "health", "everyday", "ScienceDaily Sleep", "https://www.sciencedaily.com/rss/health_medicine/sleep_disorders.xml" ],
    [ "health", "everyday", "ScienceDaily Women's Health", "https://www.sciencedaily.com/rss/health_medicine/women's_health.xml" ],
    [ "health", "research", "ScienceDaily Heart Health", "https://www.sciencedaily.com/rss/health_medicine/heart_disease.xml" ],
    [ "health", "research", "ScienceDaily Diabetes", "https://www.sciencedaily.com/rss/health_medicine/diabetes.xml" ],
    [ "health", "mind", "ScienceDaily Mental Health", "https://www.sciencedaily.com/rss/mind_brain/mental_health.xml" ],
    [ "food", "nutrition", "Harvard Nutrition Source", "https://www.hsph.harvard.edu/nutritionsource/feed/" ],
    [ "food", "nutrition", "ScienceDaily Nutrition", "https://www.sciencedaily.com/rss/health_medicine/nutrition.xml" ],
    [ "food", "recipes", "Budget Bytes", "https://www.budgetbytes.com/feed/" ],
    [ "food", "recipes", "Cookie and Kate", "https://cookieandkate.com/feed/" ],
    [ "food", "recipes", "Love and Lemons", "https://www.loveandlemons.com/feed/" ],
    [ "food", "recipes", "Skinnytaste", "https://www.skinnytaste.com/feed/" ],
    [ "food", "recipes", "Well Plated", "https://www.wellplated.com/feed/" ],
    [ "food", "recipes", "Minimalist Baker", "https://minimalistbaker.com/feed/" ],
    [ "food", "african", "Immaculate Bites", "https://www.africanbites.com/feed/" ],
    [ "food", "african", "Precious Core", "https://www.preciouscore.com/feed/" ],
    [ "fitness", "workouts", "Nerd Fitness", "https://www.nerdfitness.com/blog/feed/" ],
    [ "fitness", "running", "Runner's World", "https://www.runnersworld.com/rss/all.xml/" ],
    [ "fitness", "research", "ScienceDaily Fitness", "https://www.sciencedaily.com/rss/health_medicine/fitness.xml" ],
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
