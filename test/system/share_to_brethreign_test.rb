# frozen_string_literal: true

require "application_system_test_case"

# "Share to Brethreign" on a phone: the app holds what was shared (here a
# stand-in for its bridge, window.BrethreignShareInbox) and /share sends it to
# a breath or a status, which post it with the photo attached.
class ShareToBrethreignTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  PHOTO = Rails.root.join("test/fixtures/files/status-photo.jpg")

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("share_me", **seen)
    login_as @me, scope: :user
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    @script = nil
  end

  teardown do
    browser = page.driver.browser
    browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @script) if @script
    browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    Warden.test_reset!
  end

  # The phone app's bridge, kept across page loads like the app keeps it.
  def phone_app_holding(text:, photos: 1)
    base64 = Base64.strict_encode64(File.binread(PHOTO))
    files = Array.new(photos) { |i| { name: "card-#{i + 1}.jpg", type: "image/jpeg", size: File.size(PHOTO) } }
    share = { text: text, files: files }.to_json
    @script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)["identifier"]
      (() => {
        const KEY = "fake-share-cleared"
        window.BrethreignShareInbox = {
          pending: () => sessionStorage.getItem(KEY) ? "null" : #{share.to_json},
          file: () => sessionStorage.getItem(KEY) ? "" : "#{base64}",
          clear: () => sessionStorage.setItem(KEY, "1")
        }
      })()
    JS
  end

  test "a shared photo and words become a breath, then the page says it's shared" do
    phone_app_holding(text: "Abbie Okafor, Brand designer")
    visit share_inbox_path
    assert_selector ".shx-photo", count: 1
    assert_selector ".shx-text", text: "Abbie Okafor, Brand designer"

    find("[data-testid=share-to-breath]").click
    assert_current_path(/from_share=1/)
    assert_selector "img.eg-thumb-img", count: 1
    assert_equal 1, evaluate_script("[...document.querySelectorAll('[data-controller~=share-fill] input[type=file]')].find(i => i.multiple).files.length")
    assert_selector "trix-editor", text: "Abbie Okafor, Brand designer"

    find("button", text: /\ABreathe\z/, match: :first).click
    assert_text "Abbie Okafor, Brand designer", wait: 10
    post = @me.posts.order(:id).last
    assert_equal 1, post.images.count
    assert_includes post.content.to_plain_text, "Abbie Okafor, Brand designer"

    visit share_inbox_path
    assert_selector "[data-share-inbox-target=done]", text: "Shared"
  end

  test "a shared photo becomes a status, with the words as its caption" do
    phone_app_holding(text: "Abbie Okafor, Brand designer", photos: 2)
    visit share_inbox_path
    assert_selector ".shx-photo", count: 2
    assert_selector ".shx-note", text: "A status shows one photo: the first one."

    find("[data-testid=share-to-status]").click
    assert_selector ".st-photo-preview", visible: true, wait: 10
    assert_equal 1, evaluate_script("document.querySelector('.stc input[type=file].st-file').files.length")
    assert_field "status[body]", with: "Abbie Okafor, Brand designer", disabled: false
  end

  test "without the app, or with nothing shared, the page explains how" do
    visit share_inbox_path
    assert_selector "[data-share-inbox-target=empty]", text: "Nothing to share yet"
    assert_no_selector "[data-share-inbox-target=ready]", visible: true
  end

  test "Don't share it lets go of it" do
    phone_app_holding(text: "Not this one")
    visit share_inbox_path
    click_on "Don't share it"
    assert_selector "[data-share-inbox-target=dropped]", text: "Not shared"
    assert_equal "null", evaluate_script("window.BrethreignShareInbox.pending()")
  end

  test "the share page reads well in dark mode at phone width" do
    phone_app_holding(text: "Dark check")
    visit share_inbox_path
    page.execute_script("document.documentElement.classList.remove('theme-light'); document.documentElement.classList.add('theme-dark')")
    assert_selector ".shx-choice", count: 2
    colors = evaluate_script(<<~JS)
      (() => { const c = getComputedStyle(document.querySelector(".shx-choice")); const t = getComputedStyle(document.querySelector(".shx-choice-words strong")); return [c.backgroundColor, t.color, document.documentElement.scrollWidth, innerWidth] })()
    JS
    refute_equal colors[0], colors[1], "choice text matches its background"
    assert_operator colors[2], :<=, colors[3], "the page scrolls sideways"
  end
end
