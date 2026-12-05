# frozen_string_literal: true

require "test_helper"

# Advent on Brethreign: one door a day from 1 December, each with a verse,
# a carol and a kind act; future doors stay shut.
class AdventTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "24 doors, each complete" do
    assert_equal 24, Advent.doors.size
    assert Advent.doors.all? { |d| d.ref.present? && d.verse.present? && d.carol.present? && d.act.present? }
    assert_equal "John 3:16", Advent.door(24).ref
  end

  test "doors open one a day; later doors can't be peeked at" do
    travel_to Time.zone.local(2026, 12, 3, 12) do
      get advent_path
      assert_response :success
      assert_select "a.adv-door", count: 3
      assert_select "span.adv-door.is-locked", count: 21
      assert_select ".adv-badge", text: /Door 3/

      get advent_path(day: 1)
      assert_select ".adv-verse", text: /For unto us a child is born/

      get advent_path(day: 20)
      assert_select ".adv-badge", text: /Door 3/, msg: "a future door shows today's instead"
    end
  end

  test "guests see the verse, but the carol, kind act and sharing are for members" do
    travel_to Time.zone.local(2026, 12, 3, 12) do
      get advent_path(day: 3)
      assert_select ".adv-verse"
      assert_select "[data-testid=advent-gate] a[href=?]", new_user_registration_path
      assert_select ".adv-row", text: /O Little Town of Bethlehem/, count: 0
      assert_select "#door", text: /#{Regexp.escape(Advent.door(3).act)}/, count: 0
      assert_select "[data-testid=advent-share-picture]", count: 0

      sign_in create_member("advent_member")
      get advent_path(day: 3)
      assert_select ".adv-row", text: /O Little Town of Bethlehem/
      assert_select "[data-testid=advent-share-picture]"
      assert_select "[data-testid=advent-gate]", count: 0
    end
  end

  test "a guest who joins from a door comes back to that door" do
    travel_to Time.zone.local(2026, 12, 3, 12) do
      get advent_path(day: 2)
      assert_equal advent_path(day: 2), session["user_return_to"]
    end
  end

  test "the feed's Happening now row opens today's door, and the app strip links to it" do
    member = User.create!(username: "advent_member", email: "adv@example.com", password: SecureRandom.base58(16))
    sign_in member
    travel_to Time.zone.local(2026, 12, 5, 12) do
      get feed_path
      assert_select "a.hn-item.is-advent[href=?]", advent_path(day: 5)
      get feed_path, headers: { "User-Agent" => "Brethreign/1.0.14; Hotwire Native Android; Turbo Native Android" }
      assert_select "a.hn-item.is-advent[href=?]", advent_path(day: 5)
      assert_select "a.xmas-strip[href=?]", advent_path(day: 5)
    end
    travel_to Time.zone.local(2026, 12, 26, 12) do
      get feed_path
      assert_select "a.hn-item.is-advent", count: 0
    end
  end

  test "a shared door link previews as that door's picture, and the card carries the sharer's invite" do
    member = User.create!(username: "advent_ref", email: "advent_ref@example.com", password: SecureRandom.base58(16))
    sign_in member
    travel_to Time.zone.local(2026, 12, 3, 12) do
      get advent_path(day: 2)
      assert_select "meta[property='og:image'][content$='/og/advent/door-2.jpg']"
      card = JSON.parse(css_select("[data-controller=advent-share]").first["data-advent-share-card-value"])
      assert_equal 2, card["day"]
      assert_equal "23 days to Christmas", card["countdown"]
      assert_includes card["link"], "ref=advent_ref"
      assert_match(/\AAdvent door 2 .*Today's kind act: .*ref=advent_ref\z/m, card["share_text"])
    end
    assert File.exist?(Rails.root.join("public/og/advent/door-24.jpg"))
  end
end
