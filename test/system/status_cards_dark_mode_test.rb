# frozen_string_literal: true

require "application_system_test_case"

# Regression: in dark mode the site-wide `html.theme-dark textarea:focus` rule
# painted a dark surface over the status preview, so ready-made cards with dark
# ink (Verse of today on gold, Win of the week on mint) looked blank.
class StatusCardsDarkModeTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  teardown { Warden.test_reset! }

  test "every ready-made card stays readable in dark mode, focused" do
    member = create_member("status_dark_cards", created_at: 30.days.ago)
    member.update_columns(welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as member, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    visit new_status_path
    page.execute_script("document.documentElement.classList.add('theme-dark'); document.body.classList.add('theme-dark')")

    Status::CARDS.each do |card|
      button = all("[data-testid=status-card-#{card}]", minimum: 0).first
      next unless button

      page.execute_script("arguments[0].click()", button)
      look = page.evaluate_script(<<~JS)
        (() => {
          const t = document.querySelector('.st-preview-input')
          const s = getComputedStyle(t)
          return { focused: document.activeElement === t, bg: s.backgroundColor, color: s.color,
                   fill: s.webkitTextFillColor, ink: getComputedStyle(document.querySelector('.st-preview')).color,
                   value: t.value }
        })()
      JS
      assert look["focused"], "#{card}: the text box should be focused"
      assert_predicate look["value"], :present?, "#{card}: the card should prefill text"
      assert_equal "rgba(0, 0, 0, 0)", look["bg"], "#{card}: the text box must stay transparent over the background"
      assert_equal look["ink"], look["color"], "#{card}: text must use the background's ink colour"
      assert_equal look["ink"], look["fill"], "#{card}: text fill must use the background's ink colour"
    end
  end
end
