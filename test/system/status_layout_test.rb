# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/fake_youtube"

# The status viewer never stacks one thing on another: the song tile, the
# picture (as actually drawn, after object-fit: contain), the caption and the
# reply bar each get their own space, on a 390x844 phone and a 375x667 iPhone
# SE, in light and dark mode.
class StatusLayoutTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }.freeze
  SHOTS = ENV["STATUS_SHOTS"]
  SCREENS = { "390x844" => [ 390, 844 ], "375x667" => [ 375, 667 ] }.freeze
  FAKE_YT = FakeYouTube::SCRIPT
  SONG = { song_url: "https://www.youtube.com/watch?v=qJ_MGWio-vc", song_title: "Little Drummer Boy", song_artist: "Pentatonix",
           song_youtube_id: "qJ_MGWio-vc", song_start: 60 }.freeze

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @author = create_member("lay_author", **SEEN)
    @friend = create_member("lay_friend", **SEEN)
    ConnectionRequest.insert!({ sender_id: @friend.id, receiver_id: @author.id, status: ConnectionRequest.statuses[:accepted],
                                created_at: Time.current, updated_at: Time.current })
  end

  teardown do
    Warden.test_reset!
    ENV.delete("AI_MODERATION_STUB")
  end

  def screen(w, h)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: w, height: h, deviceScaleFactor: 2, mobile: true)
    page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: FAKE_YT)
  end

  # A photo status of a given shape, made the way the app makes them.
  def photo(width:, height:, body: nil, **attrs)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "p.jpg")
      x = Vips::Image.xyz(width, height)
      Vips::Image.bandjoin([ x[0] * (255.0 / width), x[1] * (255.0 / height), (x[0] + x[1]) * (127.0 / (width + height)) ]).cast(:uchar).jpegsave(path)
      r = StatusImage.process(path)
      s = @author.statuses.build(kind: :photo, body: body, image_width: r.width, image_height: r.height, placeholder: r.placeholder, **attrs)
      s.image.attach(io: r.io, filename: r.filename, content_type: r.content_type)
      s.save!
      s
    end
  end

  # Boxes as drawn: the picture's real rectangle inside its contain box.
  def boxes
    page.evaluate_script(<<~JS).transform_values { |b| b&.transform_keys(&:to_sym) }
      (() => {
        const box = (sel) => { const e = document.querySelector(sel); if (!e) return null; const r = e.getBoundingClientRect(); return { top: r.top, bottom: r.bottom, left: r.left, right: r.right } }
        let image = null
        const i = document.querySelector('.st-v-img')
        if (i && i.naturalWidth) {
          const r = i.getBoundingClientRect(); const s = Math.min(r.width / i.naturalWidth, r.height / i.naturalHeight)
          const w = i.naturalWidth * s, h = i.naturalHeight * s
          image = { top: r.top + (r.height - h) / 2, bottom: r.top + (r.height + h) / 2, left: r.left + (r.width - w) / 2, right: r.left + (r.width + w) / 2 }
        }
        return { image, caption: box('.st-v-caption-text'), tile: box('.st-v-yt'), foot: box('.st-v-foot'), head: box('.st-v-who'),
                 text: box('.st-v-text-body'), card: box('.st-shared-card'), shareCaption: box('.st-v-shared-caption') }
      })()
    JS
  end

  def overlap?(a, b) = a && b && a[:left] < b[:right] - 1 && b[:left] < a[:right] - 1 && a[:top] < b[:bottom] - 1 && b[:top] < a[:bottom] - 1

  def assert_apart(label, found)
    pieces = found.compact
    pieces.keys.combination(2).each do |a, b|
      refute overlap?(pieces[a], pieces[b]), "#{label}: #{a} and #{b} overlap (#{pieces[a].inspect} / #{pieces[b].inspect})"
    end
    pieces.each do |name, r|
      assert_operator r[:bottom], :<=, page.evaluate_script("window.innerHeight") + 1, "#{label}: #{name} runs off the bottom"
    end
  end

  def view(status, label)
    visit status_viewer_path(@author.username, status: status.id)
    assert_selector "[data-testid=status-frame][data-status-id='#{status.id}']"
    assert_selector ".st-v-img.is-in", wait: 10 if status.kind_photo?
    assert_selector ".st-v-yt .fake-yt" if status.song_youtube_id
    sleep 0.3
    if status.kind_photo?
      covered = page.evaluate_script("(() => { const b = document.querySelector('.st-v-backdrop').getBoundingClientRect(); const f = document.querySelector('.st-v-photo').getBoundingClientRect(); return b.left <= f.left && b.right >= f.right && b.top <= f.top && b.bottom >= f.bottom })()")
      assert covered, "#{label}: the backdrop covers the whole screen (no bare edges)"
      # WhatsApp's way: a heavily blurred copy of the picture (from its 24px
      # preview, so nothing in it can be read), the photo itself on top.
      look = page.evaluate_script("(() => { const b = document.querySelector('.st-v-backdrop'); return [b.tagName, getComputedStyle(b).filter] })()")
      assert_equal "IMG", look[0], "#{label}: the backdrop is a blurred copy of the picture"
      assert_match(/blur\(30px\)/, look[1])
    end
    # The photo fills the screen and the caption and reply bar float over
    # it, so the photo is checked against the song tile only.
    b = boxes
    refute overlap?(b[:image], b[:tile]), "#{label}: the song tile and the photo overlap"
    assert_apart("#{label} light", b.slice(:caption, :tile, :foot, :text, :card, :shareCaption))
    shot("layout-#{label}-light.png")
    page.execute_script("document.documentElement.classList.add('theme-dark'); document.body.classList.add('theme-dark')")
    assert_apart("#{label} dark", boxes.slice(:caption, :tile, :foot, :text, :card, :shareCaption))
    shot("layout-#{label}-dark.png")
  end

  def shot(name)
    return unless SHOTS

    assert_no_selector "#fc-splash:not(.is-leaving)", visible: :all, wait: 6
    page.save_screenshot(File.join(SHOTS, name))
  end

  test "every kind of status keeps its pieces apart on both phones, light and dark" do
    room = Room.create!(name: "Open Room", description: "x", is_public: true)
    breath = Post.create!(user: @author, room: room, title: "Morning mercies", content: "His mercies are new every morning. " * 6,
                          status: :published, moderation_status: :approved, published_at: 1.minute.ago)
    statuses = {
      "text-song" => @author.statuses.create!(kind: :text, body: "This chorus though 🎶", background: "night", **SONG),
      "photo-song-caption" => photo(width: 1200, height: 1500, body: "Sunday lunch with the family 🍲", **SONG),
      "christmas-card" => photo(width: 1080, height: 1920, **SONG),
      "photo-long-caption" => photo(width: 1600, height: 1000, body: "A long caption about the day. " * 12),
      "tall-photo-caption" => photo(width: 900, height: 1800, body: "Tall picture, short caption"),
      "breath-card" => StatusShare.create!(user: @author, shareable: breath, caption: "Needed this today")
    }
    SCREENS.each do |size, (w, h)|
      Warden.test_reset!
      screen(w, h)
      login_as @friend, scope: :user
      statuses.each { |label, status| view(status, "#{label}-#{size}") }
    end
  end
end
