# frozen_string_literal: true

require "application_system_test_case"

# The name and headline on the business card (/in/username) keep the card's
# own colour in both themes and on every card style. The theme layers used to
# repaint them: dark grey on the dark cards in light mode, near-white on the
# Light card in dark mode.
class BrethrenCardReadabilityTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    @me = create_member("card_reader", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    @me.profile.update!(headline: "Product designer")
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  test "name and headline keep the card's ink in light and dark, on every style" do
    Profile::CARD_STYLES.each do |style|
      @me.profile.update!(card_style: style)
      [ false, true ].each do |dark|
        visit card_path(@me.username)
        page.execute_script("for (const el of [document.documentElement, document.body]) { el.classList.toggle('theme-dark', #{dark}); el.classList.toggle('theme-light', #{!dark}) }")
        card, name, role, qr = page.evaluate_script(<<~JS)
          (() => {
            const c = (s) => { const el = document.querySelector(s); return el ? getComputedStyle(el).color : null };
            return [c(".bcard"), c(".bcard-name"), c(".bcard-role"), c(".card-qr p")]
          })()
        JS
        theme = dark ? "dark" : "light"
        assert_equal card, name, "#{style} card, #{theme} theme: name"
        assert_equal card, role, "#{style} card, #{theme} theme: headline" if role
        assert_equal "rgb(51, 70, 61)", qr, "#{style} card, #{theme} theme: QR caption"
      end
    end
  end
end
