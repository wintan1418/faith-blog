# frozen_string_literal: true

require "test_helper"

# Did You Know?, Style Notes, Wanderlist, Around the World and Documentary
# Club: complete, sourced content, posted once a day (or week), in order.
class MoreBotsTest < ActiveSupport::TestCase
  setup do
    @owner = create_member("morebots_founder")
    @owner.update_columns(role: User.roles[:super_admin])
    official = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    official.memberships.create!(user: @owner, role: :owner, status: :active, accepted_at: Time.current)
  end

  test "every fact has its detail and an https source" do
    assert_operator DidYouKnow.entries.size, :>=, 60
    DidYouKnow.entries.each do |e|
      %w[fact detail source_name].each { |k| assert e[k].present?, "#{e['fact']}: #{k}" }
      assert e["source_url"].to_s.start_with?("https://"), e["fact"]
      assert_no_match(/wikipedia\.org/i, e["source_url"], "use a primary source: #{e['fact']}")
    end
    assert_equal DidYouKnow.entries.size, DidYouKnow.entries.map { |e| e["fact"] }.uniq.size
  end

  test "style notes are complete and tasteful" do
    assert_operator StyleNotes.entries.size, :>=, 40
    StyleNotes.entries.each do |e|
      %w[title kind intro tip].each { |k| assert e[k].present?, "#{e['title']}: #{k}" }
      assert_operator Array(e["points"]).size, :>=, 3, e["title"]
      text = [ e["title"], e["intro"], e["tip"], *e["points"] ].join(" ")
      assert_no_match(/\b(sexy|seductive|revealing|cleavage|skimpy|hide (your )?flaws|slimming|weight loss|diet)\b/i, text, e["title"])
    end
  end

  test "every destination is complete with an official https source" do
    assert_operator Wanderlist.entries.size, :>=, 40
    Wanderlist.entries.each do |e|
      %w[title region intro why best_time tip source_name].each { |k| assert e[k].present?, "#{e['title']}: #{k}" }
      assert_operator Array(e["see"]).size, :>=, 3, e["title"]
      assert e["source_url"].to_s.start_with?("https://"), e["title"]
    end
  end

  test "world events have real dates in order and an https source" do
    events = AroundTheWorld.events
    assert_operator events.size, :>=, 40
    events.each do |e|
      assert Date.parse(e["starts"]) <= Date.parse(e["ends"]), e["name"]
      assert e["source_url"].to_s.start_with?("https://"), e["name"]
      %w[name place what].each { |k| assert e[k].present?, "#{e['name']}: #{k}" }
    end
  end

  test "the list bots post the next entry once a day, with the source link" do
    travel_to Time.zone.local(2026, 12, 3, 12) do
      first = DidYouKnow.post!
      assert_equal "didyouknow", first.page.handle
      assert_includes first.content.to_s, DidYouKnow.entries.first["source_url"]
      assert_nil DidYouKnow.post!
      assert_equal "stylenotes", StyleNotes.post!.page.handle
      assert_equal "wanderlist", Wanderlist.post!.page.handle
    end
    travel_to(Time.zone.local(2026, 12, 4, 12)) { assert_includes DidYouKnow.post!.title, DidYouKnow.entries.second["fact"].to_s.squish.first(40) }
  end

  test "Around the World posts the week ahead once" do
    monday = Date.new(2026, 12, 21)
    post = AroundTheWorld.post!(monday)
    assert_equal "aroundtheworld", post.page.handle
    assert_match(/This week around the world/, post.title)
    assert_nil AroundTheWorld.post!(monday)
  end

  test "Documentary Club skips unsuitable films and posts a family-friendly one" do
    crime = Bots::Tmdb::Title.new(tmdb_id: 1, kind: "movie", title: "The Serial Killer Next Door", year: "2020", overview: "A chilling look at murder " * 5,
                                  poster_url: nil, rating: "TV-MA", by: nil, where: nil, genres: [ "Documentary", "Crime" ], url: "https://www.themoviedb.org/movie/1", adult: false)
    nature = Bots::Tmdb::Title.new(tmdb_id: 2, kind: "movie", title: "Our Planet's Oceans", year: "2019", overview: "From coral reefs to the deep sea, " * 5,
                                   poster_url: nil, rating: "PG", by: "Jane Doe", where: "Netflix", genres: [ "Documentary" ], url: "https://www.themoviedb.org/movie/2", adult: false)
    titles = { 1 => crime, 2 => nature }
    Bots::Tmdb.stub(:configured?, true) do
      Bots::Tmdb.stub(:discover, ->(kind, **) { kind == "movie" ? [ [ 1, "movie" ], [ 2, "movie" ] ] : [] }) do
        Bots::Tmdb.stub(:details, ->(id, _kind) { titles.fetch(id) }) do
          post = DocumentaryClub.post!
          assert_equal "Documentary: Our Planet's Oceans (2019)", post.title
          assert_equal "docuclub", post.page.handle
          assert_includes post.content.to_plain_text, "Where to watch: Netflix"
          assert_nil DocumentaryClub.post!
        end
      end
    end
  end
  test "Documentary Club falls back to page 1 when a random page is empty, and skips Holocaust films" do
    camps = Bots::Tmdb::Title.new(tmdb_id: 3, kind: "movie", title: "Night and Fog", year: "1956", overview: "Footage of the abandoned grounds of Auschwitz and other Nazi camps, " * 3,
                                  poster_url: nil, rating: nil, by: nil, where: nil, genres: [ "Documentary", "History" ], url: "https://www.themoviedb.org/movie/3", adult: false)
    sky = Bots::Tmdb::Title.new(tmdb_id: 4, kind: "tv", title: "Cosmos", year: "1980", overview: "Carl Sagan takes viewers on a journey through the universe and our place in it, " * 2,
                                poster_url: nil, rating: "TV-G", by: nil, where: nil, genres: [ "Documentary" ], url: "https://www.themoviedb.org/tv/4", adult: false)
    discover = lambda do |kind, page:, **|
      next [] unless page == 1
      kind == "movie" ? [ [ 3, "movie" ] ] : [ [ 4, "tv" ] ]
    end
    Bots::Tmdb.stub(:configured?, true) do
      Bots::Tmdb.stub(:discover, discover) do
        Bots::Tmdb.stub(:details, ->(id, _kind) { { 3 => camps, 4 => sky }.fetch(id) }) do
          DocumentaryClub.stub(:rand, ->(range) { range.max }) do
            assert_equal "Documentary: Cosmos (1980)", DocumentaryClub.post!.title
          end
        end
      end
    end
  end
end
