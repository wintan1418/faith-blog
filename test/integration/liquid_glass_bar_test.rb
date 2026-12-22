# frozen_string_literal: true

require "test_helper"

# The phone bottom bar: a liquid glass capsule with the same five tabs as the
# apps (Feed, Rooms, Breathe, Inbox, Profile). The Bible moves to the top bar.
# Breathe sits over a gap in the glass (so it can move to the right when the
# bar collapses), beside the circle the bar collapses to and the row above it.
class LiquidGlassBarTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_member("lg_member")
  end

  test "members get Feed, Rooms, Breathe, Inbox, Profile in the glass bar" do
    sign_in @member
    get feed_path
    assert_response :success

    assert_select "nav.lg-dock[data-controller=glass-bar]" do
      assert_select ".lg-bar .lg-lens .lg-mag[data-glass-bar-target=mag]", count: 1
      labels = css_select(".lg-bar .fc-bottom-nav-item > span:last-of-type").map { |s| s.text.strip }
      assert_equal %w[Feed Rooms Inbox Profile], labels
      assert_select ".lg-bar .lg-gap", count: 1
      assert_select "button.lg-breathe.fc-bottom-nav-compose[data-action~='click->composer-modal#open']", text: /Breathe/ do
        assert_select ".lg-spin", count: 1
        assert_select "svg.lg-tick", count: 1
      end
      assert_select "button.lg-home[data-action='glass-bar#expand'][aria-hidden=true]", count: 1
      assert_select ".lg-acc.is-gone[data-glass-bar-target=acc][aria-live=polite]", count: 1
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

  test "guests keep their own five tabs in the glass bar, without Breathe or the row" do
    get rooms_path
    assert_select "nav.lg-dock .lg-bar" do
      assert_select "a.fc-bottom-nav-item", count: 5
      assert_select "a.fc-bottom-nav-item", text: /Sign In/
    end
    assert_select "nav.lg-dock .lg-breathe", count: 0
    assert_select "nav.lg-dock .lg-acc", count: 0
    assert_select "nav.lg-dock .lg-home", count: 1
  end

  test "a Live Moment happening now is handed to the bar for the row above it" do
    event = LiveEvent.create!(title: "Night of Praise", slug: "night-of-praise",
                              starts_at: 1.hour.ago, ends_at: 2.hours.from_now)
    sign_in @member
    get feed_path
    live = JSON.parse(css_select("nav.lg-dock").first["data-glass-bar-live-value"])
    assert_equal({ "title" => "Night of Praise", "url" => live_event_path(event), "slug" => "night-of-praise" }, live)
  end

  test "no Live Moment, nothing handed over" do
    LiveEvent.create!(title: "Later", slug: "later-night", starts_at: 3.hours.from_now, ends_at: 5.hours.from_now)
    sign_in @member
    get feed_path
    assert_nil css_select("nav.lg-dock").first["data-glass-bar-live-value"]
  end
end
