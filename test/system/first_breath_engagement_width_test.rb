# frozen_string_literal: true

require "application_system_test_case"

# The hello card and "Be the first to reply" strip fit a 390px phone: the
# strip scrolls sideways inside itself and never widens the page.
class FirstBreathEngagementWidthTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SHOTS = ENV["ENGAGE_SHOTS"]
  # Past their first week, so the feed shows these cards and not the first-day path.
  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current,
           created_at: 8.days.ago }.freeze

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @room = Room.create!(name: "Width Room", description: "x", is_public: true)
  end

  teardown do
    Warden.test_reset!
    ENV.delete("AI_MODERATION_STUB")
  end

  def phone
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  # The seasonal celebration pop-up sits over the page; clear it for screenshots.
  def shoot(name, selector)
    return unless SHOTS

    page.execute_script(<<~JS)
      document.querySelectorAll("[class*='celebrat'], [data-controller*='celebration']").forEach(el => el.remove());
      document.querySelector(#{selector.to_json})?.scrollIntoView({ block: "center", behavior: "instant" });
    JS
    sleep 0.3
    page.save_screenshot(File.join(SHOTS, name))
  end

  def breathe(user, at:, text:)
    Post.create!(user: user, room: @room, content: text, status: :published, moderation_status: :approved, published_at: at)
  end

  test "the hello card fits a phone" do
    newbie = create_member("eng_sys_newbie", **SEEN)
    login_as newbie, scope: :user
    phone
    visit feed_path
    card = find(".eng-hello")
    assert_text "Say hello to everyone"
    assert_operator card.evaluate_script("this.getBoundingClientRect().right"), :<=, 390
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
    shoot("hello-card-phone.png", ".eng-hello")
  end

  test "the unanswered strip is a horizontal row that fits a phone" do
    reader = create_member("eng_sys_reader", **SEEN)
    breathe(reader, at: 5.days.ago, text: "My first one, a while back")
    names = %w[Amara Lucas Priya Daniel Sofia]
    names.each_with_index do |name, i|
      author = create_member("eng_sys_#{name.downcase}", **SEEN)
      breathe(author, at: (3 + i).hours.ago,
                      text: "#{name} here: what's one habit that changed your mornings this year? I'd love some ideas to try.")
    end
    3.times { |i| breathe(reader, at: (i + 1).minutes.ago, text: "Fresh breath #{i + 1} from the reader") }
    login_as reader, scope: :user
    phone
    visit feed_path

    strip = find(".eng-wait")
    # The reader has never replied, so the strip invites a first reply (#450).
    assert_selector ".eng-wait-title", text: "Say hello to someone"
    row = find(".eng-wait-row")
    items = all(".eng-wait-item")
    assert_equal names.size, items.size
    tops = items.first(2).map { |item| item.evaluate_script("Math.round(this.getBoundingClientRect().top)") }
    assert_equal tops.first, tops.last, "items sit side by side"
    assert_operator row.evaluate_script("this.scrollWidth"), :>, row.evaluate_script("this.clientWidth"), "the row scrolls inside itself"
    assert_operator strip.evaluate_script("this.getBoundingClientRect().right"), :<=, 390
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
    shoot("unanswered-strip-phone.png", ".eng-wait")
  end
end
