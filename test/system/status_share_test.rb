# frozen_string_literal: true

require "application_system_test_case"

# "Share to my Status" from a breath's share menu, at phone width, light and dark.
class StatusShareSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }.freeze
  SHOTS = ENV["STATUS_SHOTS"]

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @sharer = create_member("sss_sharer", **SEEN)
    @writer = create_member("sss_writer", **SEEN)
    @friend = create_member("sss_friend", **SEEN)
    ConnectionRequest.insert!({ sender_id: @friend.id, receiver_id: @sharer.id, status: ConnectionRequest.statuses[:accepted],
                                created_at: Time.current, updated_at: Time.current })
    room = Room.create!(name: "Open Room", description: "x", is_public: true)
    @post = Post.create!(user: @writer, room: room, title: "Morning mercies",
                         content: "His mercies are new every morning. Great is His faithfulness, even on the hard days.",
                         status: :published, moderation_status: :approved, published_at: 1.minute.ago)
  end

  teardown do
    Warden.test_reset!
    ENV.delete("AI_MODERATION_STUB")
  end

  def phone = page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  def dark! = page.execute_script("document.documentElement.classList.add('theme-dark'); document.body.classList.add('theme-dark')")

  def shot(name)
    return unless SHOTS

    assert_no_selector "#fc-splash:not(.is-leaving)", visible: :all, wait: 6
    sleep 0.4
    page.save_screenshot(File.join(SHOTS, name))
  end

  def press(selector)
    el = find(selector)
    page.execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", el)
    el.click
  end

  test "share a breath to my status from its share menu; a connection taps the card to open it" do
    phone
    login_as @sharer, scope: :user
    visit post_path(@post)
    first("button[aria-label='Share this breath']").click
    press "a[data-testid=share-to-status]"
    assert_selector "[data-testid=share-preview]", text: "Morning mercies"
    find("#status_caption").fill_in(with: "Needed this today")
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth + 1")
    shot("share-compose.png")
    press "[data-testid=share-submit]"
    assert_selector "[data-testid=status-shared-card]", text: "Morning mercies"
    assert_selector ".st-v-shared-caption", text: "Needed this today"
    Warden.test_reset!

    login_as @friend, scope: :user
    visit status_viewer_path(@sharer.username)
    card = find("[data-testid=status-shared-card]")
    assert_text "sss_writer"
    assert_text "Tap to open"
    shot("viewer-shared.png")
    dark!
    look = page.evaluate_script("(() => { const s = getComputedStyle(document.querySelector('.st-shared-excerpt')); return [s.color, getComputedStyle(document.querySelector('.st-shared-card')).backgroundColor] })()")
    assert_equal "rgb(255, 255, 255)", look.last, "the card stays white in dark mode"
    refute_equal look.last, look.first
    %w[.st-shared-title .st-shared-excerpt .st-shared-head\ strong].each do |sel|
      color = page.evaluate_script("getComputedStyle(document.querySelector('#{sel}')).color")
      r, g, b = color.scan(/\d+/).first(3).map(&:to_i)
      assert_operator r + g + b, :<, 200, "#{sel} stays dark ink on the white card in dark mode (#{color})"
    end
    shot("viewer-shared-dark.png")
    card.click
    assert_current_path post_path(@post)
  end
end
