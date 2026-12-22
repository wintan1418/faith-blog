# frozen_string_literal: true

require "test_helper"

# The phone bottom bar: a liquid glass capsule with the same five tabs as the
# apps (Feed, Rooms, Breathe, Inbox, Profile). The Bible moves to the top bar.
class LiquidGlassBarTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_member("lg_member")
  end

  test "members get Feed, Rooms, Breathe, Inbox, Profile in the glass bar" do
    sign_in @member
    get feed_path
    assert_response :success

    assert_select "nav.lg-dock[data-controller=glass-bar]" do
      assert_select ".lg-bar .lg-lens", count: 1
      labels = css_select(".fc-bottom-nav-item > span:last-of-type").map { |s| s.text.strip }
      assert_equal %w[Feed Rooms Breathe Inbox Profile], labels
      assert_select ".fc-bottom-nav-item.is-active[aria-current=page]", text: /Feed/
      assert_select "[data-glass-bar-target=tab]", count: 4
      assert_select "a[data-testid=bottom-inbox][href=?]", conversations_path
    end
    assert_select "nav.lg-dock", text: /Bible/, count: 0
    assert_select "[data-testid=top-bible][data-action~='click->bible-drawer#open']", count: 1
  end

  test "the Inbox tab is marked open on the inbox" do
    sign_in @member
    get conversations_path
    assert_select "nav.lg-dock a.is-active[data-testid=bottom-inbox]", count: 1
  end

  test "guests keep their own five tabs in the glass bar" do
    get rooms_path
    assert_select "nav.lg-dock .lg-bar" do
      assert_select "a.fc-bottom-nav-item", count: 5
      assert_select "a.fc-bottom-nav-item", text: /Sign In/
    end
  end

  test "a Live Moment that is on now floats a live pill above the bar, except on its own page" do
    event = LiveEvent.create!(title: "Friday Night Live", slug: "lg-fnl", starts_at: 5.minutes.ago, ends_at: 2.hours.from_now)
    sign_in @member

    get rooms_path
    assert_select "nav.lg-dock a.lg-acc[data-testid=glass-live-pill][href=?]", live_event_path(event), text: /Friday Night Live/

    get live_event_path(event)
    assert_select ".lg-acc", count: 0
  end

  test "no live pill before a Live Moment starts" do
    LiveEvent.create!(title: "Friday Night Live", slug: "lg-soon", starts_at: 2.hours.from_now, ends_at: 6.hours.from_now)
    sign_in @member
    get rooms_path
    assert_select ".lg-acc", count: 0
  end
end
