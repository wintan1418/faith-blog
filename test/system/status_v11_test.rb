# frozen_string_literal: true

require "application_system_test_case"

# Status 1.1: WhatsApp-style photo captions, the emoji button for text and
# captions, rings that turn grey without a reload, and the glowing unseen ring.
class StatusV11Test < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }.freeze
  SHOTS = ENV["STATUS_SHOTS"]
  LONG = ("Sunday lunch with the whole family after service. Mum made jollof, Dad told the same story about 1998 again, " \
          "and the twins finally learned to share. Grateful for every one of them. ") * 2

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @author = create_member("v11_author", **SEEN)
    @friend = create_member("v11_friend", **SEEN)
    @other = create_member("v11_other", **SEEN)
    [ @author, @other ].each do |u|
      ConnectionRequest.insert!({ sender_id: @friend.id, receiver_id: u.id, status: ConnectionRequest.statuses[:accepted],
                                  created_at: Time.current, updated_at: Time.current })
    end
  end

  teardown do
    Warden.test_reset!
    ENV.delete("AI_MODERATION_STUB")
  end

  def phone
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  def dark! = page.execute_script("document.documentElement.classList.add('theme-dark'); document.body.classList.add('theme-dark')")

  def press(selector)
    el = find(selector)
    page.execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", el)
    el.click
  end

  def shot(name)
    return unless SHOTS

    assert_no_selector "#fc-splash:not(.is-leaving)", visible: :all, wait: 6
    page.execute_script(%(document.querySelectorAll("[class*='celebrat'], [data-controller*='celebration']").forEach(el => el.remove())))
    sleep 0.5
    page.save_screenshot(File.join(SHOTS, name))
  end

  def no_sideways_scroll!
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth + 1"), "page scrolls sideways"
  end

  # A photo status made the way the app makes them (StatusImage), of a given shape.
  def photo_status(user, width:, height:, caption:)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "p.jpg")
      x = Vips::Image.xyz(width, height)
      Vips::Image.bandjoin([ x[0] * (255.0 / width), x[1] * (255.0 / height), (x[0] + x[1]) * (127.0 / (width + height)) ]).cast(:uchar).jpegsave(path)
      result = StatusImage.process(path)
      status = user.statuses.build(kind: :photo, body: caption, image_width: result.width, image_height: result.height, placeholder: result.placeholder)
      status.image.attach(io: result.io, filename: result.filename, content_type: result.content_type)
      status.save!
      status
    end
  end

  def rect(selector)
    page.evaluate_script("(() => { const r = document.querySelector(#{selector.to_json}).getBoundingClientRect(); return { top: r.top, bottom: r.bottom, left: r.left, right: r.right, height: r.height } })()").transform_keys(&:to_sym)
  end

  def rendered_image_box
    page.evaluate_script(<<~JS)
      (() => { const i = document.querySelector('.st-v-img'); const r = i.getBoundingClientRect();
        const s = Math.min(r.width / i.naturalWidth, r.height / i.naturalHeight); const h = i.naturalHeight * s;
        return { top: r.top + (r.height - h) / 2, bottom: r.top + (r.height + h) / 2 } })()
    JS
      .transform_keys(&:to_sym)
  end

  test "captioned photos: whole picture, caption band at the bottom above the reply bar, never over the middle" do
    { "tall" => [ 900, 1600 ], "wide" => [ 1600, 900 ], "square" => [ 1200, 1200 ] }.each_with_index do |(shape, (w, h)), i|
      photo_status(@author, width: w, height: h, caption: "#{shape.capitalize} photo. #{LONG}")
      phone
      login_as @friend, scope: :user
      visit status_viewer_path(@author.username, status: @author.statuses.order(:id).last.id)
      assert_selector ".st-v-img.is-in", wait: 10
      assert_equal "contain", page.evaluate_script("getComputedStyle(document.querySelector('.st-v-img')).objectFit")
      assert_selector ".st-v-backdrop", visible: :all

      band = rect(".st-v-caption")
      foot = rect(".st-v-foot")
      image = rendered_image_box
      assert_in_delta foot[:top], band[:bottom], 2, "#{shape}: the caption sits right above the reply bar"
      assert_operator band[:top], :>=, image[:bottom] - 1, "#{shape}: the caption sits under the photo, never on it"
      assert_equal "left", page.evaluate_script("getComputedStyle(document.querySelector('.st-v-caption')).textAlign")

      lines = page.evaluate_script("(() => { const p = document.querySelector('.st-v-caption-text'); return Math.round(p.clientHeight / parseFloat(getComputedStyle(p).lineHeight)) })()")
      assert_operator lines, :<=, 3, "#{shape}: at most three lines until 'more'"
      find("[data-testid=status-caption-more]").click
      assert_selector ".st-v-caption.is-open"
      assert_selector "[data-testid=status-caption-more]", text: "less"
      progress = -> { page.evaluate_script("document.querySelectorAll('.st-v-bar i')[0].style.transform") }
      before = progress.call
      sleep 1.2
      assert_equal before, progress.call, "#{shape}: the timer waits while the caption is open"
      assert_operator rect(".st-v-caption")[:height], :>, band[:height], "#{shape}: the caption opens upwards"
      no_sideways_scroll!
      shot("viewer-caption-#{shape}.png") if i.zero?
      if shape == "tall"
        find("[data-testid=status-caption-more]").click
        dark!
        shot("viewer-caption-tall-dark.png")
      end
      Warden.test_reset!
    end
  end

  test "emoji button is visible above the text box and inserts at the cursor, light and dark" do
    phone
    login_as @author, scope: :user
    visit new_status_path
    button = find("[data-testid=status-emoji]")
    box = rect("[data-testid=status-emoji]")
    preview = rect(".st-preview")
    assert_operator box[:bottom], :<=, preview[:top], "the button sits above the card, clear of the phone keyboard"
    assert button.visible?
    dark!

    field = find(".st-preview-input")
    field.send_keys("Thank you Lord")
    page.execute_script("const t = document.querySelector('.st-preview-input'); t.setSelectionRange(5, 5)") # after "Thank"
    press "[data-testid=status-emoji]"
    assert_selector ".st-emoji-pop emoji-picker"
    assert_equal "true", find("[data-testid=status-emoji]")["aria-expanded"]
    page.execute_script(%(document.querySelector(".st-emoji-pop emoji-picker").dispatchEvent(new CustomEvent("emoji-click", { detail: { unicode: "🙏" } }))))
    assert_equal "Thank🙏 you Lord", field.value
    shot("composer-emoji-dark.png")
  end

  test "emoji in a photo caption, and the composer preview shows the caption band" do
    phone
    login_as @author, scope: :user
    visit new_status_path
    find("[data-testid=status-tab-photo]").click
    find(".st-file", visible: :all).attach_file(Rails.root.join("test/fixtures/files/status-photo.jpg"))
    assert_selector ".st-photo-preview:not([hidden])"
    caption = find("#status_caption")
    caption.fill_in(with: "Sunday lunch")
    press "[data-testid=status-caption-emoji]"
    assert_selector ".st-caption-row + .st-emoji-pop emoji-picker"
    page.execute_script(%(document.querySelector(".st-emoji-pop emoji-picker").dispatchEvent(new CustomEvent("emoji-click", { detail: { unicode: "🍲" } }))))
    assert_equal "Sunday lunch🍲", caption.value
    assert_selector ".st-photo-caption", text: "Sunday lunch🍲"
    band = rect(".st-photo-caption")
    drop = rect(".st-drop")
    assert_in_delta drop[:bottom], band[:bottom], 3, "the caption band sits at the bottom of the preview"
    shot("composer-caption-emoji.png")
    press "[data-testid=status-submit]"
    assert_selector "[data-testid=status-caption]", text: "Sunday lunch🍲", wait: 10
    assert_equal "Sunday lunch🍲", @author.statuses.last.body
  end

  test "rings turn grey as soon as the viewer closes, and stay grey after navigating away and back" do
    @author.statuses.create!(kind: :text, body: "One", background: "mint")
    @other.statuses.create!(kind: :text, body: "Two", background: "gold")
    phone
    login_as @friend, scope: :user
    visit conversations_path
    assert_selector "[data-testid=status-author][data-unseen=true]", count: 2
    shot("strip-unseen-light.png")
    first = all("[data-testid=status-author]").first
    first_name = first.text
    first.click
    assert_selector "[data-testid=status-viewer]"
    find("[data-testid=status-close]").click # history back: Turbo restores its cached copy of the feed
    assert_current_path conversations_path
    seen = find("[data-testid=status-author][data-unseen=false]")
    assert_equal first_name, seen.text
    assert seen.find(".st-ring")[:class].include?("is-seen")
    assert_equal first_name, all("[data-testid=status-author]").last.text, "seen people move after unseen ones"

    visit new_status_path
    visit conversations_path # a fresh page from the server
    assert_selector "[data-testid=status-author][data-unseen=false]", text: first_name
    assert_equal first_name, all("[data-testid=status-author]").last.text
    page.go_back
    page.go_forward
    assert_selector "[data-testid=status-author][data-unseen=false]", text: first_name
  end

  test "your own ring turns grey after you watch your status" do
    @author.statuses.create!(kind: :text, body: "Mine", background: "mint")
    phone
    login_as @author, scope: :user
    visit conversations_path
    assert_selector ".st-item-me .st-ring.is-unseen"
    find(".st-item-me .st-ring").click
    assert_selector ".st-v-text", text: "Mine"
    find("[data-testid=status-close]").click
    assert_selector ".st-item-me .st-ring.is-seen"
  end

  test "unseen rings glow and turn; seen rings are still; paused off screen; still for reduced motion" do
    @author.statuses.create!(kind: :text, body: "Hello", background: "mint")
    @other.statuses.create!(kind: :text, body: "Seen one", background: "gold").tap { |s| StatusView.create!(status: s, viewer: @friend) }
    phone
    login_as @friend, scope: :user
    visit conversations_path
    anim = ->(sel, pseudo) { page.evaluate_script("getComputedStyle(document.querySelector(#{sel.to_json}), '#{pseudo}').animationName") }
    assert_equal "st-ring-spin", anim.(".st-ring.is-unseen", "::before")
    assert_match(/st-ring-glow/, anim.(".st-ring.is-unseen", "::after"))
    assert_equal "none", page.evaluate_script("getComputedStyle(document.querySelector('.st-ring.is-seen'), '::before').content").then { |c| c == "none" || c == "normal" ? "none" : c }
    dark!
    shot("strip-unseen-dark.png")

    # The inbox list is short in this test: add room below, then scroll the strip away.
    page.execute_script(<<~JS)
      const list = document.querySelector(".msg-list"); const pad = document.createElement("div"); pad.style.height = "3000px"; list.appendChild(pad)
      list.scrollTop = 99999; window.scrollTo({ top: document.body.scrollHeight, behavior: "instant" })
    JS
    assert_selector ".st-strip.is-offscreen", wait: 3
    assert_equal "paused", page.evaluate_script("getComputedStyle(document.querySelector('.st-ring.is-unseen'), '::before').animationPlayState")

    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    visit conversations_path
    assert_equal "none", anim.(".st-ring.is-unseen", "::before")
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
  end

  WORDS = %w[grace mercy hope faith peace patience kindness goodness morning light family friends work prayer rest joy].freeze

  def long_text(chars) = Array.new(400) { |i| WORDS[i % WORDS.size] }.join(" ").first(chars)

  test "long text statuses step the type down and fit; too long gets See more, which pauses the timer" do
    sizes = { 60 => "l", 150 => "m", 250 => "s", 400 => "xs", 690 => "xxs" }
    sizes.each_key { |n| @author.statuses.create!(kind: :text, body: long_text(n), background: "evergreen") }
    phone
    login_as @friend, scope: :user
    visit status_viewer_path(@author.username)
    sizes.each_with_index do |(n, size), i|
      assert_selector ".st-v-text[data-size=#{size}]"
      fits = page.evaluate_script("(() => { const c = document.querySelector('.st-v-text'); const b = c.querySelector('.st-v-text-body').getBoundingClientRect(); return b.top >= 0 && b.bottom <= window.innerHeight && b.right <= window.innerWidth + 1 })()")
      assert fits, "#{n} chars: the text stays on screen"
      no_sideways_scroll!
      if n == 690
        # On the smallest phone (320x568) 690 characters can't fit even at the smallest size.
        page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 320, height: 568, deviceScaleFactor: 2, mobile: true)
        visit status_viewer_path(@author.username, status: @author.statuses.order(:id).last.id)
        assert_selector "[data-testid=status-see-more]"
        shot("viewer-long-text-clamped.png")
        progress = -> { page.evaluate_script("document.querySelectorAll('.st-v-bar i')[#{i}].style.transform") }
        find("[data-testid=status-see-more]").click
        assert_selector ".st-v-text.is-open"
        before = progress.call
        sleep 1.5
        assert_equal before, progress.call, "the timer waits while the full text is open"
        assert_operator page.evaluate_script("document.querySelector('.st-v-text-body').scrollHeight"), :>,
                        page.evaluate_script("document.querySelector('.st-v-text-body').clientHeight"), "the full text scrolls"
        dark!
        shot("viewer-long-text-open-dark.png")
        find("[data-testid=status-see-less]").click
        assert_selector ".st-v-text.is-clamped:not(.is-open)"
        assert_selector "[data-testid=status-see-more]"
      else
        assert_no_selector "[data-testid=status-see-more]", wait: 0.5
        page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight' }))")
      end
    end
  end

  test "composer counts to 700 and long text shrinks in the preview" do
    phone
    login_as @author, scope: :user
    visit new_status_path
    assert_selector ".st-count", text: "0/700"
    page.execute_script("const t = document.querySelector('.st-preview-input'); t.value = #{long_text(650).to_json}; t.dispatchEvent(new Event('input', { bubbles: true }))")
    assert_selector ".st-count", text: "650/700"
    assert_selector ".st-preview[data-size=xxs]"
    no_sideways_scroll!
    press "[data-testid=status-submit]"
    assert_selector "[data-testid=status-viewer]"
    assert_equal 650, @author.statuses.last.body.length
  end

  test "the share image fits long text and points to Brethreign when it's cut" do
    s = @author.statuses.create!(kind: :text, body: long_text(700), background: "night")
    phone
    login_as @author, scope: :user
    visit status_viewer_path(@author.username, status: s.id)
    page.execute_script("window.BrethreignNative = { shareImage: (d, t) => { window.__shared = d } }")
    find("[data-testid=status-share-wa]").click
    assert page.has_selector?("[data-testid=status-viewer][data-shared='1']", wait: 10)
    if SHOTS
      data = page.evaluate_script("window.__shared")
      File.binwrite(File.join(SHOTS, "share-long-text.png"), Base64.decode64(data.split(",", 2).last))
    end
    assert_operator page.evaluate_script("window.__shared.length"), :>, 20_000
  end
end
