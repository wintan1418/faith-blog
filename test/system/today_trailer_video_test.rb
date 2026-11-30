# frozen_string_literal: true

require "application_system_test_case"

# Makes a real "Brethreign today" video in the browser from the admin page.
class TodayTrailerVideoTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  teardown { Warden.test_reset! }

  test "the admin ticks cards and gets a playable video to download" do
    admin = create_member("trailer_maker", role: :admin, welcomed_at: Time.current, tour_completed_at: Time.current,
                                           onboarding_dismissed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i)
    author = create_member("joyful_member")
    BibleVerse.create!(text: "He gives strength to the weary, and increases the power of the weak.", reference: "Isaiah 40:29", active: true)
    Post.create!(user: author, content: "First week at the new job done. Grateful, tired, and learning to say I don't know yet.",
                 status: :published, kind: :breath, moderation_status: :approved, published_at: 1.hour.ago, likes_count: 4)

    login_as admin, scope: :user
    visit admin_trailer_path
    assert_text "First week at the new job"
    click_on "Make the video"
    assert_text "Ready:", wait: 120
    src = page.evaluate_script("document.querySelector('video[data-admin-trailer-target=video]').src")
    assert src.start_with?("blob:")
    assert_match(/brethreign-today-.*\.(mp4|webm)/, find("a[data-admin-trailer-target=download]")[:download])
    if ENV["TRAILER_SHOT"]
      page.execute_script("const v = document.querySelector('video'); v.style.width='540px'; v.style.height='960px'; v.currentTime = Number('#{ENV['TRAILER_SHOT']}')")
      sleep 1.5
      page.save_screenshot(Rails.root.join("tmp/trailer_#{ENV['TRAILER_SHOT']}.png"))
    end
  end

  test "in the Brethreign app the video goes to the app's own share sheet" do
    admin = create_member("trailer_app_admin", role: :admin, welcomed_at: Time.current, tour_completed_at: Time.current,
                                               onboarding_dismissed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i)
    BibleVerse.create!(text: "Be still, and know that I am God.", reference: "Psalm 46:10", active: true)
    login_as admin, scope: :user
    visit admin_trailer_path
    # The app's bridge, as the iPhone and Android apps provide it.
    page.execute_script(<<~JS)
      window.bridgeCalls = []
      window.BrethreignNative = {
        shareVideoChunk(i, b64) { window.bridgeCalls.push(["chunk", i, b64.length]) },
        shareVideo(b64, type, text) { window.bridgeCalls.push(["video", type, text]) }
      }
    JS
    click_on "Make the video"
    assert_text "Ready:", wait: 120
    click_on "Share to an app…"
    assert_text "Choose Save Video", wait: 20
    calls = page.evaluate_script("window.bridgeCalls")
    assert calls.count { |c| c[0] == "chunk" } >= 1, "the video is handed over in pieces"
    assert_equal "video", calls.last[0]
    assert_match %r{video/(mp4|webm)}, calls.last[1]
  end
end
