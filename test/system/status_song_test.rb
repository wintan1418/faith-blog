# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/fake_youtube"

# Song statuses: YouTube's own player as a visible tile in the viewer, muted
# until a tap, in step with the viewer, and a fallback when embedding is off.
# The YouTube IFrame API is replaced by a recording fake before each page loads.
class StatusSongSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }.freeze
  SHOTS = ENV["STATUS_SHOTS"]

  FAKE_YT = FakeYouTube::SCRIPT

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @author = create_member("song_author", **SEEN)
    @friend = create_member("song_friend", **SEEN)
    ConnectionRequest.insert!({ sender_id: @friend.id, receiver_id: @author.id, status: ConnectionRequest.statuses[:accepted],
                                created_at: Time.current, updated_at: Time.current })
    @song = @author.statuses.create!(kind: :text, body: "This chorus though 🎶", background: "night", song_url: "https://www.youtube.com/watch?v=qJ_MGWio-vc",
                                     song_title: "Little Drummer Boy", song_artist: "Pentatonix", song_youtube_id: "qJ_MGWio-vc", song_start: 60)
    @plain = @author.statuses.create!(kind: :text, body: "No song here", background: "mint")
  end

  teardown do
    Warden.test_reset!
    ENV.delete("AI_MODERATION_STUB")
  end

  def phone
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: FAKE_YT)
  end

  def dark! = page.execute_script("document.documentElement.classList.add('theme-dark'); document.body.classList.add('theme-dark')")
  def calls = page.evaluate_script("window.__yt.calls")

  def shot(name)
    return unless SHOTS

    assert_no_selector "#fc-splash:not(.is-leaving)", visible: :all, wait: 6
    sleep 0.4
    page.save_screenshot(File.join(SHOTS, name))
  end

  def open_song
    login_as @friend, scope: :user
    visit feed_path
    page.execute_script("try { sessionStorage.clear() } catch (_) {}")
    visit status_viewer_path(@author.username, status: @song.id)
    assert_selector "[data-testid=status-song-tile] .fake-yt"
  end

  test "the song tile is YouTube's own player, visible and at least 200x200, starting muted at the chorus" do
    phone
    open_song
    options = page.evaluate_script("window.__yt.options")
    assert_equal "https://www.youtube-nocookie.com", options["host"]
    assert_equal "qJ_MGWio-vc", options["videoId"]
    vars = options["playerVars"]
    assert_equal [ 60, 1, 1, 1 ], [ vars["start"], vars["mute"], vars["playsinline"], vars["autoplay"] ]
    assert_equal 92, vars["end"]
    box = page.evaluate_script("(() => { const r = document.querySelector('.st-v-yt-frame').getBoundingClientRect(); return [r.width, r.height] })()")
    assert_operator box.min, :>=, 200, "YouTube asks for a visible player of at least 200x200"
    assert_includes calls, "mute"
    assert_selector "[data-testid=status-song-sound]", text: "Tap for sound"
    assert_text "Little Drummer Boy"
    assert_text "Pentatonix"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth + 1")
    shot("song-tile.png")
    dark!
    shot("song-tile-dark.png")
  end

  test "tap for sound unmutes and is remembered; holding pauses; closing stops the player" do
    phone
    open_song
    find("[data-testid=status-song-sound]").click
    assert_includes calls, "unmute"
    assert_includes calls, "volume:100"
    assert_no_selector "[data-testid=status-song-sound]"
    assert_equal "on", page.evaluate_script("sessionStorage.getItem('brethreign:status-sound')")

    page.execute_script("window.__yt.calls.length = 0")
    page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: ' ' }))") # pause (space)
    assert_includes calls, "pause"
    page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: ' ' }))") # resume
    assert_includes calls, "play"

    page.execute_script("window.__yt.calls.length = 0")
    page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight' }))") # next status: the song stops
    assert_selector ".st-v-text", text: "No song here"
    assert_includes calls, "destroy"
    assert_no_selector "[data-testid=status-song-tile]"

    page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowLeft' }))") # back to the song: sound is remembered
    assert_selector "[data-testid=status-song-tile] .fake-yt"
    assert_no_selector "[data-testid=status-song-sound]"
    sleep 0.2
    assert_includes calls, "unmute"
    page.execute_script("window.__yt.calls.length = 0")
    find("[data-testid=status-close]").click
    assert_includes calls, "destroy"
  end

  test "when the video can't be embedded, an Open on YouTube link takes its place" do
    phone
    open_song
    page.execute_script("window.__yt.fire('onError', 150)")
    link = find("[data-testid=status-song-fallback]")
    assert_equal "https://www.youtube.com/watch?v=qJ_MGWio-vc", link[:href]
    assert_equal "_blank", link[:target]
    assert_no_selector "[data-testid=status-song-tile]"
    shot("song-fallback.png")
  end

  test "a song status lasts 30 seconds" do
    phone
    open_song
    duration = page.evaluate_script("document.querySelector('[data-controller=status-viewer]') && window.Stimulus.getControllerForElementAndIdentifier(document.querySelector('[data-controller=status-viewer]'), 'status-viewer').duration")
    assert_equal 30_000, duration
  end

  test "composer: a YouTube link with ?t= sets the start, and the slider shows mm:ss" do
    phone
    login_as @author, scope: :user
    visit new_status_path
    find(".st-preview-input").send_keys("Listen to this")
    find("[data-testid=status-music]").click
    find("[data-testid=status-music-song-tab]").click
    find("[data-testid=status-song-input]").fill_in(with: "https://youtu.be/qJ_MGWio-vc?t=1m20s")
    assert_selector "label", text: "Play from 1:20 for 30 seconds"
    assert_equal "80", find("[data-testid=status-song-start]").value
    find("[data-testid=status-song-start]").set(95)
    assert_selector "label", text: "Play from 1:35 for 30 seconds"
    shot("song-composer.png")
    find("button[aria-label=Done]").click
    SongLink.stub(:get, ->(*) { { title: "Little Drummer Boy", author_name: "Pentatonix" }.to_json }) do
      el = find("[data-testid=status-submit]")
      page.execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", el)
      el.click
      assert_selector "[data-testid=status-viewer]"
    end
    s = @author.statuses.order(:id).last
    assert_equal [ "qJ_MGWio-vc", 95 ], [ s.song_youtube_id, s.song_start ]
  end

  test "Christmas Share to my Status posts today's card as a photo with the song at its chorus" do
    day = Christmas2026.current
    skip "outside the Christmas season" unless day && Christmas2026.sharing?
    phone
    login_as @author, scope: :user
    visit christmas_path
    el = find("[data-testid=christmas-share-status]")
    page.execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", el)
    el.click
    assert_selector "[data-testid=status-song-tile] .fake-yt", wait: 15
    s = @author.statuses.order(:id).last
    assert s.kind_photo?, "a photo status (the day card)"
    assert_equal [ 1080, 1920 ].map { |n| n * 1440 / 1920 }, [ s.image_width, s.image_height ], "the story card, resized like every status photo"
    assert_equal [ day.song.youtube_id, day.song.start ], [ s.song_youtube_id, s.song_start ]
    assert_equal day.song.start, page.evaluate_script("window.__yt.options.playerVars.start")
    assert_selector ".st-v-img.is-in", wait: 10
    assert_selector ".st-v-toast.is-on", text: "Shared to your Status ✓"
    shot("song-christmas.png")

    # Again: today's card is replaced, with a clear message (never silent).
    visit christmas_path
    el = find("[data-testid=christmas-share-status]")
    page.execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", el)
    el.click
    assert_selector ".st-v-toast.is-on", text: "Updated your Status ✓", wait: 15
    assert_equal 1, Christmas2026.todays_statuses(@author, day).count
    assert_not Status.exists?(s.id)
    assert_selector ".st-v-img.is-in", wait: 10
    shot("AFTER-christmas-390x844-light.png")
  end

  test "Christmas share refusals show a message on the page" do
    skip "outside the Christmas season" unless Christmas2026.current && Christmas2026.sharing?
    phone
    login_as @author, scope: :user
    visit christmas_path
    page.execute_script(<<~JS)
      const real = window.fetch
      window.fetch = (url, opts) => String(url).includes("/christmas/status")
        ? Promise.resolve(new Response(JSON.stringify({ ok: false, error: "You've shared a lot in the last hour. Try again in a little while." }), { status: 429, headers: { "Content-Type": "application/json" } }))
        : real(url, opts)
    JS
    el = find("[data-testid=christmas-share-status]")
    page.execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", el)
    el.click
    assert_selector "[data-christmas-target=status]", text: "a lot in the last hour"
    assert_current_path christmas_path
    assert_not find("[data-testid=christmas-share-status]").disabled?, "the button works again"
  end
end
