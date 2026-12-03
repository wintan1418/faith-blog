# frozen_string_literal: true

require "test_helper"

# The writing bots: Brethreign Briefing and Sports Roundup turn the day's
# gathered stories into one post of bullets; Wordsmith posts a word a day.
# Each posts as its own verified page, run by the official page's owner.
class WritingBotsTest < ActiveSupport::TestCase
  setup do
    @owner = create_member("brethreign_founder")
    @owner.update_columns(role: User.roles[:super_admin])
    official = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    official.memberships.create!(user: @owner, role: :owner, status: :active, accepted_at: Time.current)
    @now = Time.zone.local(2026, 12, 3, 6, 0)
  end

  def item(bot, topic, title, source_name, ago: 1.hour)
    source = BotSource.find_or_create_by!(url: "https://#{source_name.parameterize}.example.org/rss") do |s|
      s.bot = bot
      s.topic = topic
      s.name = source_name
    end
    BotItem.create!(bot_source: source, bot: bot, topic: topic, title: title, summary: "#{title}, in short.",
                    url: "https://#{source_name.parameterize}.example.org/#{title.parameterize}",
                    url_digest: BotItem.digest_for("https://#{source_name.parameterize}.example.org/#{title.parameterize}"),
                    published_at: @now - ago, status: :live)
  end

  def news!
    @us = item("news", "us", "Congress passes the budget bill", "NPR National")
    @ng = item("news", "nigeria", "Lagos opens a new rail line", "Premium Times")
    @world = item("news", "world", "Leaders meet for climate talks", "BBC News")
    item("news", "world", "Floods hit the coast after storms", "Al Jazeera", ago: 2.hours)
    item("news", "business", "Markets steady ahead of the holidays", "BBC Business")
  end

  test "the briefing: AI bullets in sections, each linking its source, posted by Brethreign Briefing" do
    news!
    answer = { intro: "Budget news leads today.",
               sections: [ { key: "us", bullets: [ { id: 1, text: "Congress passed the budget." } ] },
                           { key: "nigeria", bullets: [ { id: 2, text: "Lagos opened a new rail line." } ] },
                           { key: "world", bullets: [ { id: 3, text: "Leaders met on climate." }, { id: 99, text: "Made up." } ] } ] }.to_json
    # As the client really answers: a message with a text part.
    answer = { "model" => "test", "content" => [ { "type" => "text", "text" => answer } ] }
    travel_to @now + 1.hour do
      post = Ai::Moderation::Client.stub(:stub?, false) do
        Ai::Moderation::Client.stub(:call, answer) { Bots::Digest.post!(:briefing) }
      end
      assert_equal "briefing", post.page.handle
      assert post.page.verified_at.present?
      assert_equal "Morning briefing · Thursday 3 December", post.title
      html = post.content.body.to_html
      assert_includes html, "Budget news leads today."
      assert_includes html, "United States"
      assert_includes html, "Nigeria &amp; Africa"
      assert_includes html, %(href="#{@ng.url}")
      assert_not_includes html, "Made up.", "a bullet must point at a real story"
      assert post.images.attached?, "the digest carries its banner"
      banner = post.images.first
      assert_equal "image/jpeg", banner.content_type
      meta = Vips::Image.new_from_buffer(banner.download, "")
      assert_equal [ 1600, 900 ], [ meta.width, meta.height ]
      assert_equal 1, post.images.count, "just the banner: no loose news photos"
      assert_nil Bots::Digest.post!(:briefing), "not twice within six hours"
    end
  end

  test "without the AI, the freshest stories per section are used" do
    news!
    travel_to @now + 1.hour do
      post = Bots::Digest.post!(:briefing)
      html = post.content.body.to_html
      assert_includes html, "Congress passes the budget bill, in short."
      assert_includes html, "Lagos opens a new rail line, in short."
      assert_includes html, "Business, tech and science"
    end
  end

  test "sports roundup from the sport gathered overnight, and nothing when there's too little" do
    travel_to @now + 3.hours do
      assert_nil Bots::Digest.post!(:sports)
      %w[Arsenal\ win\ the\ derby Lakers\ beat\ the\ Celtics Super\ Eagles\ name\ their\ squad].each { |t| item("sports", nil, t, "BBC Sport") }
      post = Bots::Digest.post!(:sports)
      assert_equal "sportsroundup", post.page.handle
      assert_equal "Sports Roundup · Thursday 3 December", post.title
      assert_includes post.content.to_plain_text, "Super Eagles name their squad"
      html = post.content.body.to_html
      football = html[/Football: Premier League, Champions League and more<\/strong><\/div><ul>(.*?)<\/ul>/m, 1].to_s
      basketball = html[/Basketball<\/strong><\/div><ul>(.*?)<\/ul>/m, 1].to_s
      assert_includes football, "Super Eagles"
      assert_includes basketball, "Lakers", "the NBA goes under Basketball, whatever the AI says"
    end
  end

  test "Wordsmith: the word follows the date, once a day, with meaning, example and tip" do
    travel_to Time.zone.local(2026, 12, 25, 8) do
      post = Wordsmith.post!
      assert_equal "Word of the day: Emmanuel", post.title
      text = post.content.to_plain_text
      assert_includes text, "Meaning:"
      assert_includes text, "God with us"
      assert_includes text, "English tip:"
      assert_equal "wordsmith", post.page.handle
      assert_nil Wordsmith.post!
    end
    assert_equal "Serendipity", Wordsmith.word_for(Date.new(2026, 12, 3))["word"]
    assert_equal "Renewal", Wordsmith.word_for(Date.new(2027, 1, 1))["word"]
    assert Wordsmith.words.all? { |w| %w[word say type meaning example].all? { |k| w[k].present? } }
  end

  test "sections are topped up when the AI writes too few, and one outlet can't crowd out the rest" do
    travel_to @now do
      15.times { |i| item("sports", nil, "Yahoo story number #{i} about baseball", "Yahoo Sports", ago: (i + 1).minutes) }
      [ "Arsenal beat Chelsea in the Premier League", "Salah scores twice as Liverpool go top", "Tottenham sack their manager after defeat",
        "Villa reach the Champions League last sixteen", "Newcastle keeper saves three penalties", "Man City sign a young striker" ]
        .each_with_index { |title, i| item("sports", nil, title, "BBC Premier League", ago: (30 + i).minutes) }
      answer = { "content" => [ { "type" => "text", "text" => { intro: "Big day.", sections: [ { key: "all", bullets: [ { id: 1, text: "One story." } ] } ] }.to_json } ] }
      post = Ai::Moderation::Client.stub(:stub?, false) do
        Ai::Moderation::Client.stub(:call, answer) { Bots::Digest.post!(:sports, now: @now + 1.hour) }
      end
      football = post.content.body.to_html[/Champions League and more<\/strong><\/div><ul>(.*?)<\/ul>/m, 1].to_s
      assert_operator football.scan("<li>").size, :>=, 5, "football topped up to five"
      assert_includes football, "Premier League"
      assert_operator post.content.body.to_html.scan("Yahoo Sports").size, :<=, 12
    end
  end

  test "the 3pm and 7:30pm rounds only carry what's new since the last briefing, and wait four hours" do
    news!
    travel_to(@now + 1.hour) { assert_equal "Morning briefing · Thursday 3 December", Bots::Digest.post!(:briefing).title }

    @now = Time.zone.local(2026, 12, 3, 14, 0)
    item("news", "us", "Senate confirms the new judge", "NPR National")
    item("news", "nigeria", "Abuja hosts a trade fair", "Premium Times")
    item("news", "world", "A new space telescope launches", "BBC News")
    travel_to(Time.zone.local(2026, 12, 3, 9, 0)) { assert_nil Bots::Digest.post!(:briefing), "too soon after the morning" }
    travel_to Time.zone.local(2026, 12, 3, 15, 0) do
      post = Bots::Digest.post!(:briefing)
      assert_equal "Afternoon briefing · Thursday 3 December", post.title
      html = post.content.body.to_html
      assert_includes html, "Senate confirms the new judge"
      assert_not_includes html, "Congress passes the budget bill"
    end
    travel_to(Time.zone.local(2026, 12, 3, 19, 30)) { assert_nil Bots::Digest.post!(:briefing), "nothing new since 3pm" }
  end

  test "the job runs each bot" do
    travel_to Time.zone.local(2026, 12, 4, 8) do
      assert_difference -> { Post.count }, 1 do
        BotWriterJob.perform_now("words")
      end
    end
  end
end
