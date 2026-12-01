# frozen_string_literal: true

require "application_system_test_case"

# "Share as a picture" on /advent draws today's door as a card with a QR code
# that brings people back to the door (with the sharer's invite).
class AdventShareCardTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  teardown { Warden.test_reset! }

  test "today's door becomes a picture card, in story and square" do
    travel_to Time.zone.local(2026, 12, 1, 12) do
      member = create_member("advent_sharer", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
      login_as member, scope: :user
      visit advent_path
      find("[data-testid=advent-share-picture]").click
      assert_selector "dialog.adv-card-sheet canvas[data-testid=advent-card-canvas]", wait: 10
      size = page.evaluate_script("(() => { const c = document.querySelector('dialog.adv-card-sheet canvas'); return c.width + 'x' + c.height })()")
      assert_equal "1080x1920", size
      if ENV["SAVE_CARD"]
        data = page.evaluate_script("document.querySelector('dialog.adv-card-sheet canvas').toDataURL('image/png')")
        File.binwrite(Rails.root.join("tmp/advent-story.png"), Base64.decode64(data.split(",", 2).last))
      end
      find("dialog.adv-card-sheet [data-format=square]").click
      assert_equal "1080x1080", page.evaluate_script("(() => { const c = document.querySelector('dialog.adv-card-sheet canvas'); return c.width + 'x' + c.height })()")
      if ENV["SAVE_CARD"]
        data = page.evaluate_script("document.querySelector('dialog.adv-card-sheet canvas').toDataURL('image/png')")
        File.binwrite(Rails.root.join("tmp/advent-square.png"), Base64.decode64(data.split(",", 2).last))
      end
    end
  end
end
