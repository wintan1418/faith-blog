# frozen_string_literal: true

require "application_system_test_case"

# The inbox's "Active now" row is wider than the screen once a dozen people
# are online. A finger swipes it; a computer has no sideways wheel and the
# scrollbar was hidden, so the people past the edge could not be reached
# (Dec 2026). The last person must be reachable by swipe on a phone, by the
# arrows with a mouse, and by Tab from the keyboard (active_strip_controller.js).
class InboxActiveNowScrollTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 820 ]

  setup do
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("active_row_me", **seen)
    friend = nil
    OnlinePresence::LIMIT.times do |i|
      friend = create_member("active_row_#{i}", **seen, last_seen_at: (i + 1).seconds.ago)
    end
    Message.create!(conversation: Conversation.find_or_create_between!(@me, friend), sender: friend, body: "Hello")
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  test "a phone swipes the row to the last person, and the page itself stays put" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    visit conversations_path
    assert_selector ".msg-active-person", count: OnlinePresence::LIMIT
    execute_script("document.querySelector('.msg-active').scrollIntoView({ block: 'center', behavior: 'instant' })")
    assert_not last_person_in_view?, "the row should be wider than a phone"

    6.times do
      x, y = swipe_start
      swipe(x, y, -260)
      break if last_person_in_view?
    end

    assert last_person_in_view?, "the last person never came into view: #{row_state}"
    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, evaluate_script("window.innerWidth")
    assert_equal 0, evaluate_script("window.scrollX")
  end

  test "a computer reaches the last person with the arrows and with the keyboard" do
    visit conversations_path
    assert_selector ".msg-active-person", count: OnlinePresence::LIMIT
    assert_not last_person_in_view?, "the row should be wider than the list column"
    assert_selector ".msg-active.has-more-end"
    assert_no_selector ".msg-active.has-more-start"

    # The arrows are for a mouse; a CI runner's Chrome reports no hover.
    if evaluate_script("matchMedia('(hover: hover) and (pointer: fine)').matches")
      assert_no_selector ".msg-active-arrow.is-prev", visible: true
      6.times do
        break unless has_selector?(".msg-active-arrow.is-next", visible: true, wait: 1)

        find(".msg-active-arrow.is-next").click
        sleep 0.6 # the smooth scroll
      end
      assert last_person_in_view?, "the next arrow never reached the last person: #{row_state}"
      assert_no_selector ".msg-active-arrow.is-next", visible: true
      assert_selector ".msg-active-arrow.is-prev", visible: true
      execute_script("document.querySelector('.msg-active-row').scrollLeft = 0")
      assert_selector ".msg-active.has-more-end:not(.has-more-start)"
    end

    execute_script("[...document.querySelectorAll('.msg-active-person')].pop().focus()")
    assert_selector ".msg-active-person:last-child:focus"
    assert_selector ".msg-active.has-more-start:not(.has-more-end)"
    assert last_person_in_view?, "focusing the last person did not scroll it into view: #{row_state}"
  end

  private

  # A point in the gap between two people, right of the middle: a finger held
  # on a person opens their brethren card (peek_controller.js), and a slow
  # machine can take long enough between touch events to count as a hold.
  def swipe_start
    evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector('.msg-active-row').getBoundingClientRect()
        const person = [...document.querySelectorAll('.msg-active-person')]
          .map((p) => p.getBoundingClientRect())
          .find((r) => r.right > row.left + row.width / 2 && r.right + 12 < row.right)
        return [person.right + 6, person.top + person.height / 2]
      })()
    JS
  end

  def swipe(x, y, dx)
    touch("touchStart", x, y)
    10.times do |i|
      sleep 0.016 # one frame per step, like a finger
      touch("touchMove", x + (dx * (i + 1) / 10.0), y)
    end
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
    sleep 0.5 # the scroll settles
  end

  def touch(type, x, y)
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: type, touchPoints: [ { x: x, y: y } ])
  end

  # Fully inside the row's box and the window.
  def last_person_in_view?
    evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector('.msg-active-row')
        const last = [...row.querySelectorAll('.msg-active-person')].pop().getBoundingClientRect()
        const box = row.getBoundingClientRect()
        return last.left >= box.left - 1 && last.right <= Math.min(box.right, window.innerWidth) + 1
      })()
    JS
  end

  def row_state
    evaluate_script("(() => { const r = document.querySelector('.msg-active-row'); return { scrollLeft: r.scrollLeft, clientWidth: r.clientWidth, scrollWidth: r.scrollWidth } })()").inspect
  end
end
