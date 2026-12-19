require "test_helper"

# Reels layout C: one cover per person on the feed row, each person's reels
# back to back in the player, a filter for one person, and a profile tab.
class ReelsByPersonTest < ActionDispatch::IntegrationTest
  include ReelHelpers

  setup do
    @ada = create_member("rl_ada", role: :admin)
    @kofi = create_member("rl_kofi", role: :admin)
    @member = create_member("rl_viewer")
    @ada1 = published_reel(@ada, caption: "Ada one")
    @kofi1 = published_reel(@kofi, caption: "Kofi one")
    @ada2 = published_reel(@ada, caption: "Ada two")
    @ada1.update_columns(created_at: 3.hours.ago)
    @kofi1.update_columns(created_at: 2.hours.ago)
    @ada2.update_columns(created_at: 1.hour.ago)
  end

  def captions = css_select("[data-testid=reel] .rl-caption").map { |p| p.text.strip }

  test "the player keeps each person's reels together, newest person first" do
    sign_in @member
    get reels_path
    assert_equal [ "Ada two", "Ada one", "Kofi one" ], captions
    assert_select "[data-testid=reel-place]", text: "1 of 2"
    assert_select "[data-testid=reel-author][href=?]", reels_path(by: "rl_ada")
  end

  test "a person's reels get a bar each and next/previous taps, like Stories" do
    sign_in @member
    get reels_path(by: "rl_ada")
    first, second = css_select("[data-testid=reel]")
    assert_equal 2, first.css(".rl-segs span").size
    assert first.at_css("[data-testid=reel-next]")
    assert_nil first.at_css("[data-testid=reel-prev]")
    assert second.at_css("[data-testid=reel-prev]")
    assert_nil second.at_css("[data-testid=reel-next]")
    assert_equal 1, second.css(".rl-segs .is-done").size
  end

  test "someone with one reel gets no bars or taps" do
    sign_in @member
    get reels_path(by: "rl_kofi")
    assert_select "[data-testid=reel-segments]", count: 0
    assert_select "[data-testid=reel-next]", count: 0
  end

  test "?by shows one person's reels only, with their name on top" do
    sign_in @member
    get reels_path(by: "RL_Kofi")
    assert_equal [ "Kofi one" ], captions
    assert_select "[data-testid=reels-by]", text: /Kofi|rl_kofi/
  end

  test "?from starts with that person, then everyone else" do
    sign_in @member
    get reels_path(from: "rl_kofi")
    assert_equal [ "Kofi one", "Ada two", "Ada one" ], captions
  end

  test "a shared reel plays first, then the rest of that person's" do
    get reel_path(@ada1)
    assert_equal [ "Ada one", "Ada two", "Kofi one" ], captions
  end

  test "the feed row shows one cover per person, with their picture and +N" do
    sign_in @member
    get feed_path
    assert_select "[data-testid=reel-shelf-card]", count: 2
    assert_select "[data-testid=reel-shelf-card][href=?]", reels_path(from: "rl_ada")
    assert_select "[data-testid=reel-shelf-card] .rl-shelf-av", count: 2
    assert_select "[data-testid=reel-shelf-more]", count: 1, text: "+1"
  end

  test "people with reels you haven't watched get a ring and come first" do
    sign_in @member
    post view_reel_path(@ada1), as: :json
    post view_reel_path(@ada2), as: :json
    get feed_path

    cards = css_select("[data-testid=reel-shelf-card]")
    assert_equal reels_path(from: "rl_kofi"), cards.first["href"]
    assert_equal "true", cards.first["data-unseen"]
    assert_equal "false", cards.last["data-unseen"]
  end

  test "profiles get a Reels tab once someone has posted" do
    sign_in @member
    get user_path("rl_ada")
    assert_select ".profile-tab", text: "Reels"
    get user_path("rl_ada", tab: "reels")
    assert_select "[data-testid=profile-reels] a.pf-reel", count: 2
    get user_path("rl_viewer")
    assert_select ".profile-tab", text: "Reels", count: 0
  end
end
