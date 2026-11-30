# frozen_string_literal: true

require "test_helper"

# The logo dresses for Christmas: a hat from 1 December, the Santa suit from
# the 20th, all red on Christmas Day, the hat again until Epiphany.
class ChristmasLogoTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "the stage follows the calendar" do
    stage = ->(m, d) { ChristmasHelper.stage_on(Date.new(m == 1 ? 2027 : 2026, m, d)) }
    assert_nil stage.(11, 29)
    assert_equal :hat, stage.(11, 30)
    assert_equal :hat, stage.(12, 1)
    assert_equal :hat, stage.(12, 19)
    assert_equal :suit, stage.(12, 20)
    assert_equal :suit, stage.(12, 24)
    assert_equal :christmas, stage.(12, 25)
    assert_equal :hat, stage.(12, 26)
    assert_equal :hat, stage.(1, 6)
    assert_nil stage.(1, 7)
  end

  test "pages show the hat in December, the suit from the 20th, and nothing in November" do
    travel_to Time.zone.local(2026, 11, 29, 12) do
      get root_path
      assert_select ".br-logo-hat", count: 0
      assert_select "html[data-xmas]", count: 0
    end
    travel_to Time.zone.local(2026, 12, 1, 12) do
      get root_path
      assert_select "html[data-xmas=hat]"
      assert_select "svg.br-logo .br-logo-hat"
      assert_select "svg.br-logo clipPath", count: 0
    end
    travel_to Time.zone.local(2026, 12, 21, 12) do
      get root_path
      assert_select "svg.br-logo clipPath"
      assert_select "svg.br-logo .br-logo-mark[style*='#c8102e']"
      assert_select "svg.br-logo .br-logo-word[style]", count: 0
    end
    travel_to Time.zone.local(2026, 12, 25, 12) do
      get root_path
      assert_select "svg.br-logo .br-logo-word[style*='#c8102e']"
    end
  end

  test "only admins can preview a stage" do
    member = User.create!(username: "xmas_member", email: "xm@example.com", password: SecureRandom.base58(16))
    travel_to Time.zone.local(2026, 11, 29, 12) do
      sign_in member
      get feed_path(xmas: "christmas")
      assert_select "html[data-xmas]", count: 0
    end
  end

  test "the start screen says Santa came early in December, and greets app members once a day" do
    travel_to Time.zone.local(2026, 12, 3, 12) do
      get root_path
      assert_select "#fc-splash.is-xmas .fc-splash-word", text: "breathe", count: 3
      assert_select "#fc-splash .fc-splash-season", text: "Santa came early"
      assert_select "#fc-splash .br-logo-hat"
      assert_select "#fc-splash[data-once-a-day]", count: 0

      get root_path, headers: { "User-Agent" => "Brethreign/1.0.13 Hotwire Native iOS" }
      assert_select "#fc-splash.is-xmas[data-once-a-day]"
    end
    travel_to Time.zone.local(2026, 12, 25, 12) do
      get root_path
      assert_select "#fc-splash .fc-splash-season", text: "Merry Christmas family"
    end
    travel_to Time.zone.local(2026, 11, 29, 12) do
      get root_path
      assert_select "#fc-splash .fc-splash-word", text: "breathe", count: 3
      assert_select "#fc-splash .fc-splash-season", count: 0
      get root_path, headers: { "User-Agent" => "Brethreign/1.0.13 Hotwire Native iOS" }
      assert_select "#fc-splash", count: 0
    end
  end

  test "in the apps the feed opens with a Christmas strip (the native bar hides the hat)" do
    member = User.create!(username: "xmas_app", email: "xapp@example.com", password: SecureRandom.base58(16))
    app = { "User-Agent" => "Brethreign/1.0.14; Hotwire Native Android; Turbo Native Android" }
    sign_in member
    travel_to Time.zone.local(2026, 12, 3, 12) do
      get feed_path, headers: app
      assert_select ".xmas-strip strong", text: "Santa came early"
      assert_select ".xmas-strip .br-logo-hat"
      get feed_path
      assert_select ".xmas-strip", count: 0
    end
    travel_to Time.zone.local(2026, 11, 29, 12) do
      get feed_path, headers: app
      assert_select ".xmas-strip", count: 0
    end
  end
end
