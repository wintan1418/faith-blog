# frozen_string_literal: true

require "application_system_test_case"

# Admin on a phone (the founder opens it from the app's ☰ menu): every main
# page fits the screen with no sideways scrolling of the whole page, and the
# section menu opens with readable labels.
class AdminMobileTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SHOTS = ENV["ADMIN_SHOTS_DIR"]

  PAGES = {
    "dashboard" => :admin_root_path,
    "users" => :admin_users_path,
    "posts" => :admin_posts_path,
    "reports" => :admin_reports_path,
    "moderation" => :admin_moderation_reviews_path,
    "joins" => :admin_joins_path,
    "live" => :admin_live_events_path,
    "announcements" => :admin_announcements_path
  }.freeze

  setup do
    @admin = create_member("phone_admin", role: :admin, welcomed_at: Time.current,
                           tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    author = create_member("phone_author_long_username_xx")
    3.times do |i|
      Post.create!(user: author, title: "A breath with quite a long title to see how it wraps #{i}",
                   content: "Some words for breath #{i}", status: :published, featured: i.zero?)
    end
    post = Post.last
    Report.create!(reporter: @admin, reportable: post, reason: "Reported for testing the admin list on a phone.")
    AiModerationReview.create!(reviewable: post, user: author, severity: "low", recommended_action: "allow")
    LiveEvent.create!(title: "The Experience 22", slug: "te22", starts_at: 1.day.from_now, ends_at: 1.day.from_now + 6.hours)
    Announcement.create!(kind: :new_member, user: author, title: "#{author.username} joined", published_at: 1.minute.ago)
    login_as @admin, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    Warden.test_reset!
  end

  test "every main admin page fits a phone screen" do
    too_wide = PAGES.filter_map do |name, helper|
      visit public_send(helper)
      assert_selector ".admin-page-title"
      page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS
      width, viewport = page.evaluate_script("[document.documentElement.scrollWidth, window.innerWidth]")
      "#{name} (#{width} > #{viewport})" if width > viewport + 1
    end
    assert_empty too_wide, "these admin pages scroll sideways on a phone"
  end

  test "the Menu button opens every section by name, and tables read as labelled cards" do
    visit admin_posts_path
    find("[data-testid=admin-mobile-menu] summary").click
    within(".admin-mobile-sheet") do
      assert_link "Reports"
      assert_link "Live Moments"
      click_link "Reports"
    end
    assert_selector ".admin-page-title", text: "Reports"
    assert_no_selector ".admin-mobile-sheet", visible: true

    visit admin_posts_path
    assert_selector "table.admin-cards td[data-label='Author']", text: "phone_author_long_username_xx"
    return unless SHOTS

    find("[data-testid=admin-mobile-menu] summary").click
    page.save_screenshot(File.join(SHOTS, "menu-open.png"))
  end
end
