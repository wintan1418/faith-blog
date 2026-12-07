# frozen_string_literal: true

require "application_system_test_case"

# Press the first letter and slide to the last (or tap first, then last):
# the word is painted, struck off, and can be shared to the feed.
class WordHuntSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  CELL = 34 # phone cell size

  setup do
    @hunt = WordHunt::Generator.create!(random: Random.new(5))
    @member = create_member("tracer", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as @member, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  teardown { Warden.test_reset! }

  def touch(type, point = nil)
    pts = point ? [ { x: point[0], y: point[1] } ] : []
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: type, touchPoints: pts)
  end

  def short_across = @hunt.words.find { |w| w["dr"].zero? && w["word"].length <= 6 }
  def last_of(w) = [ w["r"] + w["dr"] * (w["word"].length - 1), w["c"] + w["dc"] * (w["word"].length - 1) ]

  # Scroll the board so the word is in view; return screen points for two cells.
  def points_for(w)
    last = last_of(w)
    page.execute_script(<<~JS)
      const s = document.querySelector('.wh-board-wrap'); s.scrollIntoView({ behavior: 'instant', block: 'start' });
      s.scrollLeft = Math.min(#{w['c']}, #{last[1]}) * #{CELL} - 40; s.scrollTop = #{w['r']} * #{CELL} - 100;
    JS
    sleep 0.4
    js = "(r, c) => { const s = document.querySelector('.wh-board-wrap'); const b = s.getBoundingClientRect(); " \
         "return [ b.left + 10 + c * #{CELL} + 17 - s.scrollLeft, b.top + 10 + r * #{CELL} + 17 - s.scrollTop ].map(Math.round) }"
    [ page.evaluate_script("(#{js})(#{w['r']}, #{w['c']})"), page.evaluate_script("(#{js})(#{last[0]}, #{last[1]})") ]
  end

  test "pressing the first letter and sliding to the last finds the word" do
    visit word_hunt_path
    find(".wh-guide summary").click if page.has_css?(".wh-guide[open]", wait: 1) # the guide shows the first time
    w = short_across
    a, b = points_for(w)
    page.driver.browser.action.move_to_location(*a).pointer_down(:left).move_to_location((a[0] + b[0]) / 2, a[1])
        .move_to_location(*b).pointer_up(:left).perform
    assert_selector ".wh-toast", text: "You found #{w['word']}"
    assert_selector "#wh-word-#{w['word']}.is-found", text: "tracer", visible: :all
    assert_selector ".wh-share", text: "You found #{w['word']}!"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
  end

  test "tapping the first letter, then the last, finds the word too" do
    visit word_hunt_path
    w = short_across
    a, b = points_for(w)
    page.driver.browser.action.move_to_location(*a).click.perform
    assert_selector ".wh-toast", text: "Now tap the last letter"
    assert_equal a, points_for_cell(w["r"], w["c"]), "the page didn't move between the taps"
    page.driver.browser.action.move_to_location(*b).click.perform
    assert_selector ".wh-toast", text: "You found #{w['word']}"
  end

  def points_for_cell(r, c)
    page.evaluate_script("(() => { const s = document.querySelector('.wh-board-wrap'); const b = s.getBoundingClientRect(); " \
                         "return [ b.left + 10 + #{c} * #{CELL} + 17 - s.scrollLeft, b.top + 10 + #{r} * #{CELL} + 17 - s.scrollTop ].map(Math.round) })()")
  end

  test "on a phone: hold the first letter, then slide to the last" do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    visit word_hunt_path
    w = short_across
    a, b = points_for(w)
    touch("touchStart", a)
    sleep 0.45 # hold until it lights up
    touch("touchMove", [ (a[0] + b[0]) / 2, a[1] ])
    touch("touchMove", b)
    touch("touchEnd")
    assert_selector ".wh-toast", text: "You found #{w['word']}"
  end

  test "on a phone: a quick one-finger swipe looks around and doesn't trace" do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    visit word_hunt_path
    w = short_across
    a, b = points_for(w)
    touch("touchStart", a)
    touch("touchMove", [ a[0] - 30, a[1] + 40 ])
    touch("touchMove", [ b[0], a[1] + 90 ])
    touch("touchEnd")
    sleep 0.6
    assert_no_selector ".wh-toast", text: /found|Now tap|straight lines/
    assert_equal 0, @hunt.finds.count
  end

  test "on a phone: tap the first letter, then the last" do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    visit word_hunt_path
    w = short_across
    a, b = points_for(w)
    touch("touchStart", a); touch("touchEnd")
    assert_selector ".wh-toast", text: "Now tap the last letter"
    touch("touchStart", b); touch("touchEnd")
    assert_selector ".wh-toast", text: "You found #{w['word']}"
  end

  test "on a phone the grid comes first, with a one-line hint and the guide a tap away" do
    visit word_hunt_path
    assert_selector ".wh-hint", text: "Hold the first letter, then slide to the last"
    assert_no_selector ".wh-guide[open]"
    click_button "How to play"
    assert_selector ".wh-guide[open]", text: "It turns your colour for everyone"
  end
end
