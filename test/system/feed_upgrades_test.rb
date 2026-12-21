# frozen_string_literal: true

require "application_system_test_case"

# The feed upgrades in a real browser at phone size: the time dividers, the
# long-read "Continue reading" bar, the quiet action row on one line, the
# best reply opening the thread, and the caught-up line, in light and dark.
class FeedUpgradesSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SHOTS = Rails.root.join("tmp/screenshots/feed_upgrades")

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me  = create_member("fus_me", feed_seen_at: 3.hours.ago, **seen)
    @ada = create_member("fus_ada", **seen)
    @tim = create_member("fus_tim", **seen)
    @room = Room.create!(name: "Upgrade Room", description: "x", room_type: :general, is_public: true)
    @fresh = breath(@ada, "Fresh this hour", at: 20.minutes.ago)
    @ask = breath(@tim, "Please pray for my exams", at: 40.minutes.ago, prayer_status: :prayer_pending)
    PrayerIntercession.create!(post: @ask, user: @ada)
    @long = breath(@ada, "A long walk home", at: 2.days.ago, long_form: true, content: "Word " * 900)
    @talked = breath(@tim, "Grace in small things", at: 26.hours.ago)
    Comment.create!(post: @talked, user: @ada, content: "This made me cry, thank you", moderation_status: :approved)
    Comment.create!(post: @talked, user: @me, content: "Same here", moderation_status: :approved)
    breath(@tim, "From last month", at: 20.days.ago)
    login_as @me, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    FileUtils.mkdir_p(SHOTS)
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    Warden.test_reset!
  end

  def breath(user, title, at:, **attrs)
    Post.create!({ user: user, room: @room, title: title, content: "Body of #{title}", status: :published,
                   moderation_status: :approved, published_at: at }.merge(attrs))
  end

  def card(post) = find("##{ActionView::RecordIdentifier.dom_id(post)}")

  def dark!(on)
    page.execute_script("for (const el of [document.documentElement, document.body]) { el.classList.toggle('theme-dark', #{on}); el.classList.toggle('theme-light', #{!on}) }")
  end

  test "time dividers label the older breaths and restart after the caught-up line" do
    visit feed_path
    assert_selector "[data-testid=caught-up-fresh]"
    labels = all("#feed_list > .fu-time", minimum: 3).map { |e| e.text.strip.downcase }
    assert_includes labels, "yesterday"
    assert_includes labels, "earlier this week"
    assert_includes labels, "earlier this month"
    # The first older breath after the caught-up line gets its own label.
    before = page.evaluate_script("document.getElementById('#{ActionView::RecordIdentifier.dom_id(@talked)}').previousElementSibling.textContent")
    assert_equal "yesterday", before.strip.downcase
  end

  test "a long read you stopped part way through offers Continue reading" do
    visit post_path(@long)
    page.execute_script("window.scrollTo(0, document.querySelector('.post-body').offsetTop + document.querySelector('.post-body').offsetHeight * 0.4)")
    sleep 0.3
    stored = page.evaluate_script("localStorage.getItem('br:read:#{@long.id}')").to_i
    assert_operator stored, :>, 5

    visit feed_path
    resume = card(@long).find("[data-testid=read-resume]", visible: true)
    assert_text "Continue reading"
    assert_match(/\d+% read/, resume.text)
    page.execute_script("arguments[0].scrollIntoView({block: 'center'})", resume)
    sleep 2
    page.execute_script("arguments[0].scrollIntoView({block: 'center'})", resume)
    page.save_screenshot(SHOTS.join("long_read_light.png").to_s)
  end

  test "the action row is one line and the best reply opens the thread" do
    visit feed_path
    row = card(@talked).find("footer.fu-actions")
    heights = row.all(".fc-breath-action", minimum: 4).map { |b| b.rect.y.round }
    assert_equal 1, heights.uniq.size, "every action on one line"
    assert_operator row.rect.height, :<, 56

    card(@talked).find("[data-testid=top-reply]").click
    within card(@talked) do
      assert_selector ".fc-inline-comment", text: "This made me cry", wait: 5
    end
  end

  test "screenshots in light and dark" do
    visit feed_path
    assert_selector "[data-testid=caught-up-fresh]"
    [ false, true ].each do |on|
      dark!(on)
      tag = on ? "dark" : "light"
      { "prayer" => card(@ask), "caught_up" => find("[data-testid=caught-up-fresh]"), "reply" => card(@talked) }.each do |name, el|
        page.execute_script("arguments[0].scrollIntoView({block: 'center'})", el)
        sleep 0.2
        page.save_screenshot(SHOTS.join("#{name}_#{tag}.png").to_s)
      end
      # No dark block in light mode: the caught-up card is a light surface.
      next if on

      bg = page.evaluate_script("getComputedStyle(document.querySelector('.fu-caught')).backgroundColor")
      channels = bg.scan(/\d+/).first(3).map(&:to_i)
      assert_operator channels.sum / 3, :>, 200, "caught-up card is light in light mode (#{bg})"
    end
  end
end
