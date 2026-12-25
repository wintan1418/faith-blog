# frozen_string_literal: true

require "application_system_test_case"

# Founder report, 25 Dec 2026: "the card picture for your status sharing is
# crashing". In the apps, "Card picture for your status or story" on
# /in/username was a plain link to share.png. Hotwire Native turned the tap
# into a page visit, the answer was a PNG and not a page, and the screen failed
# to load. In the apps the tap must hand the picture to the share sheet and
# stay on the card.
class CardShareImageInAppTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  APP_USER_AGENT = "Brethreign/1.0.27; NativeShare; NativeDownloads; Hotwire Native Android; Turbo Native Android; " \
                   "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) " \
                   "Version/4.0 Chrome/133.0.0.0 Mobile Safari/537.36"

  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ], options: { name: :android_card_share_390 } do |options|
    options.add_argument("--user-agent=#{APP_USER_AGENT}")
    options.add_emulation(device_metrics: { width: 390, height: 844, pixelRatio: 2, touch: true })
  end

  setup do
    release = Announcement.maximum(:id).to_i
    @ada = create_member("cardpic_ada", welcomed_at: Time.current, seen_release_id: release)
    login_as @ada, scope: :user
  end

  teardown { Warden.test_reset! }

  test "app: the card picture goes to the share sheet and the card stays open" do
    visit card_path(@ada.username)
    assert_selector "body.hotwire-native"
    # The app's bridge, as the Android app injects it.
    execute_script(<<~JS)
      window.__shared = []
      window.BrethreignNative = Object.assign(window.BrethreignNative || {}, {
        shareFile: (url, name, type, text) => window.__shared.push({ url, name, type, text })
      })
    JS

    find(".bc-share-image").click

    assert_equal 1, evaluate_script("window.__shared.length")
    shared = evaluate_script("window.__shared[0]")
    assert_match %r{/in/#{@ada.username}/share\.png\z}, shared["url"]
    assert_equal "#{@ada.username}-brethren-card.png", shared["name"]
    assert_equal "image/png", shared["type"]
    assert_match "/in/#{@ada.username}", shared["text"]
    assert_equal card_path(@ada.username), URI(current_url).path
    assert_equal 1, page.driver.browser.window_handles.size
  end
end
