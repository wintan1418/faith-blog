# frozen_string_literal: true

require "application_system_test_case"

# Statuses on a 390px phone: making a text and a photo status, the strip's
# seen/unseen rings, tapping and swiping through the viewer with real touch
# events, reacting and replying, and Share to WhatsApp Status building an
# image without leaving the page.
class StatusesSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SHOTS = ENV["STATUS_SHOTS"]
  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }.freeze
  PHOTO = Rails.root.join("test/fixtures/files/status-photo.jpg")

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @author = create_member("stsys_author", **SEEN)
    @friend = create_member("stsys_friend", **SEEN)
    @other = create_member("stsys_other", **SEEN)
    [ @author, @other ].each do |u|
      ConnectionRequest.insert!({ sender_id: @friend.id, receiver_id: u.id, status: ConnectionRequest.statuses[:accepted],
                                  created_at: Time.current, updated_at: Time.current })
    end
  end

  teardown do
    Warden.test_reset!
    ENV.delete("AI_MODERATION_STUB")
  end

  def phone(touch: false)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1) if touch
  end

  def touch(type, point = nil)
    pts = point ? [ { x: point[0], y: point[1] } ] : []
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: type, touchPoints: pts)
  end

  def tap_at(x, y)
    touch("touchStart", [ x, y ])
    touch("touchEnd")
  end

  def swipe(from, to)
    touch("touchStart", from)
    3.times { |i| touch("touchMove", [ from[0] + (to[0] - from[0]) * (i + 1) / 3, from[1] + (to[1] - from[1]) * (i + 1) / 3 ]) }
    touch("touchEnd")
  end

  def no_sideways_scroll!
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth + 1"), "page scrolls sideways"
  end

  def shot(name)
    return unless SHOTS

    assert_no_selector "#fc-splash:not(.is-leaving)", visible: :all, wait: 6
    sleep 0.4
    page.execute_script(%(document.querySelectorAll("[class*='celebrat'], [data-controller*='celebration']").forEach(el => el.remove())))
    sleep 0.35
    page.save_screenshot(File.join(SHOTS, name))
  end

  # The phone tab bar is fixed to the bottom: bring a control to the middle first.
  def press(selector)
    el = find(selector)
    page.execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", el)
    el.click
  end

  def current_status_id = find("[data-testid=status-frame]")["data-status-id"].to_i

  test "make a text status from a ready-made card" do
    phone
    login_as @author, scope: :user
    visit new_status_path
    assert_selector ".st-preview"
    no_sideways_scroll!
    shot("composer-text.png")
    find("[data-testid=status-card-pray]").click
    find(".st-preview-input").send_keys("my exams on Monday")
    # Full screen, like WhatsApp: the palette and T buttons step through colours and fonts.
    assert_selector ".stc .st-preview[data-st-bg=evergreen][data-font=sans]"
    find("[data-testid=status-palette]").click
    assert_selector ".st-preview[data-st-bg=mint]"
    find("[data-testid=status-font]").click
    assert_selector ".st-preview[data-font=serif]"
    find("[data-testid=status-font]").click
    find("[data-testid=status-font]").click
    assert_selector ".st-preview[data-font=sans]"
    assert_no_selector "[data-testid=status-card-pray]" # the ideas make way once you type
    press(".st-swatch[title='Sunrise']")
    shot("composer-text-filled.png")
    press "[data-testid=status-submit]"

    assert_selector "[data-testid=status-viewer] .st-v-text", text: "Please pray for me: my exams on Monday"
    s = @author.statuses.last
    assert_equal [ "pray", "sunrise" ], [ s.card, s.background ]
    shot("viewer-mine-text.png")
  end

  test "make a photo status: resized in the browser, re-encoded on the server" do
    phone
    login_as @author, scope: :user
    visit new_status_path
    find("[data-testid=status-tab-photo]").click
    find(".st-file", visible: :all).attach_file(PHOTO)
    assert_selector ".st-photo-preview:not([hidden])"
    find("#status_caption").fill_in(with: "Sunday lunch with the family")
    no_sideways_scroll!
    shot("composer-photo.png")
    press "[data-testid=status-submit]"

    assert_selector ".st-v-img.is-in", wait: 10
    s = @author.statuses.last
    assert s.kind_photo?
    assert_equal "image/webp", s.image.blob.content_type
    assert_operator s.image.blob.byte_size, :<, File.size(PHOTO)
    shot("viewer-mine-photo.png")
  end

  test "the strip shows unseen, then seen" do
    @author.statuses.create!(kind: :text, body: "Good morning!", background: "mint")
    phone
    login_as @friend, scope: :user
    visit conversations_path
    assert_selector ".st-ring.is-unseen"
    no_sideways_scroll!
    shot("strip.png")
    find("[data-testid=status-author]").click
    assert_selector ".st-v-text", text: "Good morning!"
    visit conversations_path
    assert_selector ".st-ring.is-seen"
    assert_no_selector ".st-ring.is-unseen"
  end

  test "tap and swipe through the viewer with touch" do
    one = @author.statuses.create!(kind: :text, body: "First thought", background: "evergreen")
    two = @author.statuses.create!(kind: :text, body: "Second thought", background: "night")
    @other.statuses.create!(kind: :text, body: "Hello from Ada", background: "gold")
    phone(touch: true)
    login_as @friend, scope: :user
    visit conversations_path
    visit status_viewer_path(@author.username)
    assert_selector ".st-v-text", text: "First thought"
    no_sideways_scroll!
    shot("viewer-text.png")

    tap_at(330, 420) # right side: next
    assert_selector ".st-v-text", text: "Second thought"
    assert_equal two.id, current_status_id
    tap_at(40, 420) # left side: back
    assert_selector ".st-v-text", text: "First thought"
    assert_equal one.id, current_status_id

    swipe([ 300, 420 ], [ 80, 430 ]) # swipe left: next person
    assert_selector ".st-v-text", text: "Hello from Ada"
    swipe([ 80, 420 ], [ 320, 425 ]) # swipe right: previous person
    assert_selector ".st-v-text", text: /thought/
    assert_no_selector ".is-turn-prev" # the turn to them has finished

    swipe([ 200, 300 ], [ 205, 560 ]) # swipe down: close
    assert_current_path conversations_path
    assert_equal 3, StatusView.where(viewer_id: @friend.id).count
  end

  test "react and reply" do
    s = @author.statuses.create!(kind: :text, body: "Got the job!", background: "mint")
    phone
    login_as @friend, scope: :user
    visit status_viewer_path(@author.username)
    # The bar: Reply, a heart and reshare. The reactions rise when you reply.
    assert_selector "[data-testid=status-heart]"
    assert_selector "[data-testid=status-reshare]"
    assert_no_selector "[data-testid=status-react-rooting]"
    find("[data-testid=status-open-reactions]").click
    assert_selector ".st-v-frame.is-replying"
    shot("viewer-reactions.png")
    find("[data-testid=status-react-rooting]").click
    assert_no_selector ".st-v-frame.is-replying"
    assert_selector "[data-testid=status-heart].is-on", text: "💪"
    find("[data-testid=status-reply-input]").fill_in(with: "Congratulations!")
    assert_no_selector "[data-testid=status-heart]" # the send button takes its place
    find("[data-testid=status-reply-send]").click
    assert_selector ".st-v-toast", text: "Reply sent"
    assert_equal "rooting", s.status_reactions.find_by(user: @friend).kind
    assert_equal "Congratulations!", Message.last.body
    assert_equal s, Message.last.status

    # The heart on its own is a love reaction.
    find("[data-testid=status-heart]").click
    assert_selector "[data-testid=status-heart].is-on", text: "❤️"
    assert_equal "heart", s.status_reactions.find_by(user: @friend).reload.kind
  end

  test "the author sees who viewed, and Share to WhatsApp Status makes an image without navigating" do
    s = @author.statuses.create!(kind: :text, body: "Be still, and know.", background: "evergreen", font: "serif")
    StatusView.create!(status: s, viewer: @friend)
    phone
    login_as @author, scope: :user
    visit status_viewer_path(@author.username)
    assert_selector "[data-testid=status-seen-by][aria-label^='Seen by 1.']", text: "1"
    find("[data-testid=status-seen-by]").click
    assert_selector ".st-v-person", text: "stsys_friend"
    shot("viewer-seen-by.png")
    find(".st-v-sheet-head button").click

    page.execute_script(<<~JS)
      window.BrethreignNative = { shareImage: (dataUrl, text) => { window.__shared = { size: dataUrl.length, text: text, url: dataUrl } } }
    JS
    find("[data-testid=status-share-wa]").click
    assert page.has_selector?("[data-testid=status-viewer][data-shared='1']", wait: 10)
    shared = page.evaluate_script("window.__shared && { size: window.__shared.size, text: window.__shared.text }")
    assert_operator shared["size"], :>, 20_000
    assert_includes shared["text"], "/join/#{@author.username}"
    assert_current_path status_viewer_path(@author.username)
    if SHOTS
      data = page.evaluate_script("window.__shared.url")
      File.binwrite(File.join(SHOTS, "whatsapp-share.png"), Base64.decode64(data.split(",", 2).last))
    end
  end

  test "emoji: the picker opens on demand and inserts at the cursor" do
    phone
    login_as @author, scope: :user
    visit new_status_path
    assert_no_selector ".st-emoji-pop emoji-picker", visible: :all # not built until opened
    field = find(".st-preview-input")
    field.send_keys("Thank you Lord ")
    press "[data-testid=status-emoji]"
    assert_selector ".st-emoji-pop emoji-picker"
    # Pick through the picker's own event (its shadow DOM is a library detail).
    page.execute_script(%(document.querySelector(".st-emoji-pop emoji-picker").dispatchEvent(new CustomEvent("emoji-click", { detail: { unicode: "🙏" } }))))
    assert_equal "Thank you Lord 🙏", field.value
    no_sideways_scroll!
    shot("composer-emoji.png")
    press "[data-testid=status-submit]"
    assert_selector ".st-v-text", text: "Thank you Lord 🙏"
    assert_equal "Thank you Lord 🙏", @author.statuses.last.body
  end

  test "music sheet: pick a soundtrack and a start point" do
    phone
    login_as @author, scope: :user
    visit new_status_path
    find(".st-preview-input").send_keys("Quiet morning")
    press "[data-testid=status-music]"
    assert_selector "dialog.st-music-sheet[open]"
    within("dialog.st-music-sheet") do
      find("[data-testid=status-track-calm-morning]").click
      assert_selector "[data-testid=status-track-calm-morning][aria-pressed=true]"
      find("#st-start-range").set(8)
    end
    no_sideways_scroll!
    shot("composer-music.png")
    within("dialog.st-music-sheet") { find("button[aria-label=Done]").click }
    assert_selector ".st-music-label", text: "Morning Stillness"
    press "[data-testid=status-submit]"
    assert_selector "[data-testid=status-viewer]"
    s = @author.statuses.last
    assert_equal [ "calm-morning", 8 ], [ s.soundtrack_key, s.soundtrack_start ]
  end

  test "viewer: soundtrack starts muted, the speaker turns it on, closing stops it; song card links out" do
    @author.statuses.create!(kind: :text, body: "Holy ground", background: "evergreen", soundtrack_key: "worship-holy-ground", soundtrack_start: 4)
    @author.statuses.create!(kind: :text, body: "On repeat", background: "night", song_url: "https://open.spotify.com/track/7",
                             song_title: "Way Maker", song_artist: "Sinach")
    phone
    login_as @friend, scope: :user
    visit status_viewer_path(@author.username)
    assert_selector "[data-testid=status-sound][aria-pressed=false]"
    assert_selector ".st-v-track", text: "Holy Ground"
    assert_equal true, page.evaluate_script("document.querySelector('[data-testid=status-viewer]').dataset.sound === 'off'")
    find("[data-testid=status-sound]").click
    assert_selector "[data-testid=status-sound][aria-pressed=true]"
    assert_selector "[data-testid=status-viewer][data-sound=on]"
    shot("viewer-sound.png")

    find("[data-testid=status-frame]").execute_script("") # stay on page
    page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight' }))")
    song = find("[data-testid=status-song]")
    assert_equal "https://open.spotify.com/track/7", song[:href]
    assert_equal "_blank", song[:target]
    assert_text "Way Maker"
    assert_text "Listen on Spotify"
    assert_no_selector "[data-testid=status-sound]"
    no_sideways_scroll!
    shot("viewer-song.png")
  end

  test "dark mode: the emoji button, music sheet, song field and song card stay readable" do
    @author.statuses.create!(kind: :text, body: "On repeat", background: "night", song_url: "https://open.spotify.com/track/7",
                             song_title: "Way Maker", song_artist: "Sinach")
    phone
    login_as @author, scope: :user
    visit new_status_path
    dark = "document.documentElement.classList.add('theme-dark'); document.body.classList.add('theme-dark')"
    page.execute_script(dark)
    style = ->(sel) { page.evaluate_script("(() => { const s = getComputedStyle(document.querySelector(#{sel.to_json})); return [s.color, s.backgroundColor] })()") }
    contrast = lambda do |(fg, bg)|
      lum = ->(c) { r, g, b = c.scan(/[\d.]+/).first(3).map { |v| v.to_f / 255 }.map { |v| v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055)**2.4 }; 0.2126 * r + 0.7152 * g + 0.0722 * b }
      a, b = [ lum.(fg), lum.(bg) ].sort.reverse
      (a + 0.05) / (b + 0.05)
    end

    press "[data-testid=status-music]"
    find("[data-testid=status-music-song-tab]").click
    field = find("[data-testid=status-song-input]")
    field.click
    field.fill_in(with: "https://open.spotify.com/track/7")
    assert_operator contrast.(style.("[data-testid=status-song-input]")), :>=, 4.5, "song link field"
    assert_operator contrast.([ style.(".st-music-card strong").first, style.("dialog.st-music-sheet").last ]), :>=, 4.5, "sheet title"
    find("[role=tab][data-music-tab=library]").click
    assert_operator contrast.([ style.(".st-track-title").first, style.(".st-track").last ]), :>=, 4.5, "track names"
    shot("composer-music-dark.png")
    find("button[aria-label=Done]").click

    visit status_viewer_path(@author.username)
    page.execute_script(dark)
    assert_operator contrast.([ style.(".st-v-song strong").first, "rgb(240, 240, 240)" ]), :>=, 4.5, "song card title"
    shot("viewer-song-dark.png")
  end
end
