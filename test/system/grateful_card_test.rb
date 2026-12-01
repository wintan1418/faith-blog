# frozen_string_literal: true

require "application_system_test_case"

# After posting on /grateful the share card opens: "Day N of 31", the
# member's thanks and a QR code to the challenge, in story and square.
class GratefulCardTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  teardown { Warden.test_reset! }

  test "post a thanks, then share it as a picture" do
    travel_to Time.zone.local(2026, 12, 2, 12) do
      member = create_member("grateful_sharer", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
      GratitudeEntry.post!(user: member, day: 1, body: "my mother's laugh")
      login_as member, scope: :user
      visit grateful_path
      fill_in "gr-body", with: "a new job after a long, hard wait"
      click_on "Post my thanks"
      assert_selector "dialog.adv-card-sheet canvas[data-testid=grateful-card-canvas]", wait: 10
      size = -> { page.evaluate_script("(() => { const c = document.querySelector('dialog.adv-card-sheet canvas'); return c.width + 'x' + c.height })()") }
      assert_equal "1080x1920", size.call
      save = lambda do |name|
        next unless ENV["SAVE_CARD"]
        data = page.evaluate_script("document.querySelector('dialog.adv-card-sheet canvas').toDataURL('image/png')")
        File.binwrite(Rails.root.join("tmp/#{name}.png"), Base64.decode64(data.split(",", 2).last))
      end
      save.call("grateful-story")
      find("dialog.adv-card-sheet [data-format=square]").click
      assert_equal "1080x1080", size.call
      save.call("grateful-square")
    end
  end
end
