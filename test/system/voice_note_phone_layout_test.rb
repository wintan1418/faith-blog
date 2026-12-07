# frozen_string_literal: true

require "application_system_test_case"

# Founder report (Dec 2026): in the inbox on a phone, doing a voice note made
# the page "break out" sideways. Checked at 360 and 390 wide with the Android
# app's user agent and Chrome's fake microphone, so the real recorder runs:
# a thread with voice notes, recording, the listen-back preview, and playing.
# Screenshots go to SHOT_DIR when it's set.
class VoiceNotePhoneLayoutTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  APP_USER_AGENT = "Brethreign/1.0.17; Hotwire Native Android; Turbo Native Android; NativeShare; NativeDownloads; " \
                   "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) " \
                   "Version/4.0 Chrome/133.0.0.0 Mobile Safari/537.36"

  driven_by :selenium, using: :headless_chrome, screen_size: [ 360, 780 ], options: { name: :android_voice_360 } do |options|
    options.add_argument("--user-agent=#{APP_USER_AGENT}")
    options.add_argument("--use-fake-device-for-media-stream")
    options.add_argument("--use-fake-ui-for-media-stream")
    options.add_argument("--autoplay-policy=no-user-gesture-required")
    options.add_emulation(device_metrics: { width: 360, height: 780, pixelRatio: 2, touch: true })
  end

  setup do
    release = Announcement.maximum(:id).to_i
    @ada = create_member("ada_voice_layout", welcomed_at: Time.current, seen_release_id: release)
    @ben = create_member("ben_voice_layout", welcomed_at: Time.current, seen_release_id: release)
    @chat = Conversation.find_or_create_between!(@ada, @ben)
    [ @ada, @ben ].each do |sender|
      note = @chat.messages.new(sender: sender, body: "")
      note.voice_note.attach(io: StringIO.new(wav), filename: "voice-note.wav", content_type: "audio/wav")
      note.save!(validate: false)
    end
    @chat.messages.create!(sender: @ada, body: "Listen to this when you can, it blessed me today")
    login_as @ben, scope: :user
  end

  teardown { Warden.test_reset! }

  [ 360, 390 ].each do |width|
    test "#{width}px: recording, listening back and playing voice notes never widen the page" do
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: 800, deviceScaleFactor: 2, mobile: true)
      visit conversation_path(@chat)
      assert_selector ".msg-voice-player", count: 2
      assert_fits(width, "thread")

      find(".msg-voice-play", match: :first).click
      assert_selector ".msg-voice-player.is-playing"
      assert_fits(width, "playing")

      find("[data-dm-composer-target=recordBtn]").click
      assert_selector ".msg-recording:not(.hidden)"
      sleep 1.2
      assert_fits(width, "recording")

      find(".msg-recording-stop").click
      assert_selector ".msg-voice-preview:not(.hidden)"
      assert_selector ".msg-send:not(.hidden)"
      assert_fits(width, "preview")
      right = page.evaluate_script("document.querySelector('.msg-send').getBoundingClientRect().right")
      assert_operator right, :<=, width, "Send stays on screen"
    end
  end

  private

  def assert_fits(width, state)
    shot("voice-#{width}-#{state}")
    scroll, inner = page.evaluate_script("[document.documentElement.scrollWidth, window.innerWidth]")
    assert_operator scroll, :<=, inner + 1, "#{state}: the page is #{scroll}px wide on a #{inner}px screen"
    wide = page.evaluate_script(<<~JS)
      [...document.querySelectorAll('.msg-composer *, .msg-voice-player *')]
        .filter(el => el.getClientRects().length && el.getBoundingClientRect().right > window.innerWidth + 1)
        .map(el => (el.className && el.className.baseVal !== undefined ? el.className.baseVal : el.className) || el.tagName).slice(0, 6)
    JS
    assert_empty wide, "#{state}: these run off the right edge at #{width}px"
    spill = page.evaluate_script(<<~JS)
      [...document.querySelectorAll('.msg-recording:not(.hidden), .msg-voice-preview:not(.hidden), .msg-compose')].flatMap(bar => {
        const box = bar.getBoundingClientRect()
        return [...bar.children].filter(el => el.getClientRects().length)
          .filter(el => { const r = el.getBoundingClientRect(); return r.width && (r.right > box.right + 1 || r.left < box.left - 1) })
          .map(el => el.className || el.tagName)
      })
    JS
    assert_empty spill, "#{state}: these stick out of their bar at #{width}px"
    wrapped = page.evaluate_script("[...document.querySelectorAll('.msg-recording:not(.hidden) > *')].filter(el => el.getClientRects().length > 1 || el.getBoundingClientRect().height > 48).map(el => el.className)")
    assert_empty wrapped, "#{state}: these wrap onto two lines at #{width}px"
  end

  def shot(name)
    dir = ENV["SHOT_DIR"] or return
    page.save_screenshot(File.join(dir, "#{name}.png"))
  end

  def wav
    rate = 8000
    samples = (0...(rate * 3)).map { |i| (Math.sin(2 * Math::PI * 440 * i / rate) * 2000).to_i }.pack("s<*")
    "RIFF".b + [ 36 + samples.bytesize ].pack("V") + "WAVEfmt ".b +
      [ 16, 1, 1, rate, rate * 2, 2, 16 ].pack("VvvVVvv") + "data".b + [ samples.bytesize ].pack("V") + samples
  end
end
