# frozen_string_literal: true

require "application_system_test_case"

# On a phone the Feed draws its first few cards at once and the rest of page
# one right after. In a real browser the list must end up exactly as the
# server sent it, page two must follow it, and Back must bring it all back.
class FeedFirstPaintSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("ffp_me", created_at: 30.days.ago, **seen)
    authors = [ create_member("ffp_ada", **seen), create_member("ffp_tim", **seen) ]
    @posts = 30.times.map do |i|
      Post.create!(user: authors[i % 2], title: "Breath #{i}", content: "A quiet word number #{i}. " * 8,
                   status: :published, moderation_status: :approved, published_at: (i * 40 + 3).minutes.ago)
    end
    login_as @me, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    Warden.test_reset!
  end

  def live_ids
    page.evaluate_script("[...document.querySelectorAll('#feed_list > article')].map(a => a.id)")
  end

  # The order the server sent, read from a fresh copy of the same page (the
  # template's cards included), with the same snapshot.
  def sent_ids
    # (Building the page again can take a while on a busy test machine.)
    using_wait_time(30) { fetch_sent_ids }
  end

  def fetch_sent_ids
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      fetch(location.href).then(r => r.text()).then(html => {
        const doc = new DOMParser().parseFromString(html, "text/html")
        const list = doc.querySelector("#feed_list")
        const kids = [...list.children].flatMap(el => el.tagName === "TEMPLATE" ? [...el.content.children] : [el])
        done(kids.filter(el => el.tagName === "ARTICLE").map(el => el.id))
      })
    JS
  end

  test "the deferred cards go in where they belong, page two follows, and Back keeps them" do
    visit feed_path
    assert_no_selector "template[data-controller=feed-rest]", visible: :all
    first_page = live_ids
    assert_equal FeedController::PER_PAGE, first_page.size
    assert_equal sent_ids, first_page, "the list is exactly what the server sent"

    page.execute_script("window.scrollTo(0, document.body.scrollHeight)")
    assert_selector "#feed_list > article", minimum: 30, wait: 10
    both = live_ids
    assert_equal first_page, both.first(FeedController::PER_PAGE), "page two comes after page one"
    assert_equal both.uniq, both, "nothing twice"
    assert_equal @posts.map { |p| "post_#{p.id}" }.sort, both.sort, "every breath is there"

    # (A script click: the push-notification ask can sit over the card.)
    page.execute_script("document.querySelector(arguments[0]).click()", "##{first_page[10]} .fc-breath-title")
    assert_current_path(/\/posts\//)
    page.go_back
    assert_selector "#feed_list > article", minimum: 30, wait: 10
    assert_equal both, live_ids, "Back brings the whole list back in order"
  end
end
