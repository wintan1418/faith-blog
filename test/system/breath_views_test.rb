# frozen_string_literal: true

require "application_system_test_case"

# The view count sits at the end of a card's engagement row on a phone
# without wrapping the row or widening the page.
class BreathViewsSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  test "the view count fits a 390px card" do
    author = create_member("views_sys_author")
    reader = create_member("views_sys_reader", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    room = Room.create!(name: "Views Sys Room", description: "x", room_type: :general, is_public: true)
    post = Post.create!(user: author, room: room, title: "Seen a lot", content: "Words", status: :published, comments_count: 12, reshares_count: 3)
    post.update_columns(views_count: 48_200)
    login_as reader, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    visit feed_path

    stat = find("##{ActionView::RecordIdentifier.dom_id(post, :reaction_summary)} .fc-breath-views", text: "48.2K")
    row = find("##{ActionView::RecordIdentifier.dom_id(post, :reaction_summary)}")
    assert_operator row.evaluate_script("this.getBoundingClientRect().height"), :<, 44, "the engagement row stays on one line"
    assert_operator stat.evaluate_script("this.getBoundingClientRect().right"), :<=, 390
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
  ensure
    Warden.test_reset!
  end
end
