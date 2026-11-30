# frozen_string_literal: true

require "test_helper"

# Brethreign Screen: film and series picks that only reach members after an
# admin approves them, shown in Updates › Screen and now and then in the feed.
class ScreenBotTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  MOVIE = {
    "id" => 1061699, "title" => "The Six Triple Eight", "release_date" => "2024-12-06", "adult" => false,
    "overview" => "During World War II, the only Women's Army Corps unit of colour sorts a backlog of mail.",
    "poster_path" => "/poster.jpg", "genres" => [ { "name" => "Drama" }, { "name" => "History" } ],
    "release_dates" => { "results" => [ { "iso_3166_1" => "US", "release_dates" => [ { "certification" => "PG-13" } ] } ] },
    "watch/providers" => { "results" => { "NG" => { "flatrate" => [ { "provider_name" => "Netflix" } ] } } },
    "credits" => { "crew" => [ { "job" => "Director", "name" => "Tyler Perry" } ] }
  }.freeze

  setup do
    @pass = SecureRandom.base58(16)
    @admin = User.create!(username: "screen_admin", email: "screen-admin@example.com", password: @pass, role: :admin)
    @member = User.create!(username: "screen_member", email: "screen-member@example.com", password: @pass)
  end

  def with_tmdb(&block)
    ENV["TMDB_READ_TOKEN"] = "test-token"
    Bots::Http.stub(:get, ->(url, **) { url.include?("/movie/1061699") ? MOVIE.to_json : { "results" => [ { "id" => 1061699 } ] }.to_json }, &block)
  ensure
    ENV.delete("TMDB_READ_TOKEN")
  end

  def add_pick
    with_tmdb do
      Bots::ScreenScout.add(name: "The Six Triple Eight", kind: "movie", topic: "everyday",
                            post: "855 Black women sorted 17 million letters. Have you watched it?",
                            content_notes: "War scenes, some language.", discernment: "Faithful work when overlooked.")
    end
  end

  test "TMDB facts become a pick: rating, director, where to watch, poster and link" do
    item = add_pick
    assert item.pending?
    assert_equal "screen", item.bot
    assert_equal "Film · 2024 · PG-13 · Tyler Perry", item.screen_meta
    assert_equal "Netflix", item.where_to_watch
    assert_equal "https://image.tmdb.org/t/p/w342/poster.jpg", item.image_url
    assert_equal "https://www.themoviedb.org/movie/1061699", item.url
  end

  test "nothing reaches members until an admin approves it, then it shows with its notes" do
    item = add_pick
    sign_in @member
    get feed_updates_path(bot: "screen")
    assert_select ".fc-bot-title", text: "The Six Triple Eight", count: 0

    sign_out @member
    sign_in @admin
    get admin_bots_path
    assert_select "#screen-queue textarea[name=summary]", text: /17 million letters/
    patch admin_review_bot_item_path(item), params: { decision: "approve", topic: "everyday",
                                                       summary: "855 women, 17 million letters.", content_notes: "War scenes.",
                                                       discernment: "Overlooked people doing faithful work." }
    assert item.reload.live?

    sign_out @admin
    sign_in @member
    get feed_updates_path(bot: "screen", topic: "everyday")
    assert_select ".fc-screen .fc-bot-title", text: "The Six Triple Eight"
    assert_select ".fc-screen-meta", text: "Film · 2024 · PG-13 · Tyler Perry"
    assert_select ".fc-screen-where", text: "Watch on Netflix"
    assert_select ".fc-screen-notes", text: "War scenes."
    assert_select ".fc-screen-think", text: /Overlooked people/
    assert_select ".fc-screen-credit", text: /TMDB/
    get feed_updates_path(bot: "screen", topic: "faith")
    assert_select ".fc-screen", count: 0
  end

  test "skipping keeps a pick off for good, and only admins can review" do
    item = add_pick
    sign_in @member
    patch admin_review_bot_item_path(item), params: { decision: "approve" }
    assert item.reload.pending?

    sign_out @member
    sign_in @admin
    patch admin_review_bot_item_path(item), params: { decision: "skip" }
    assert item.reload.skipped?
  end

  test "the hourly feed run leaves Screen alone; the weekly scout does nothing without TMDB" do
    assert_not_includes Bots::Catalog.feed_keys, "screen"
    assert_includes Bots::Catalog.keys, "screen"
    assert_equal [], Bots::ScreenScout.call
  end
end
