# frozen_string_literal: true

require "test_helper"

# Who viewed your profile: once a day, never your own, never between blocked
# people; private viewers shown by company or field; the two alerts and caps.
class ProfileViewsTest < ActiveSupport::TestCase
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @owner = create_member("viewed_vic")
    @owner.profile.update!(city: cities(:lagos))
    @fan = create_member("fan_femi")
    @fan.profile.update!(city: cities(:lagos), industry: "Technology")
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "counted once a day, with where they came from" do
    assert ProfileViews.record!(viewed: @owner, viewer: @fan, referer: "https://brethreign.com/search?q=vic")
    assert_nil ProfileViews.record!(viewed: @owner, viewer: @fan)
    view = ProfileView.last
    assert_equal "search", view.source
    assert_equal "Lagos", view.viewer_city
    assert_equal @fan.display_name, view.label
    travel 1.day do
      assert ProfileViews.record!(viewed: @owner, viewer: @fan, via: "card")
      assert_equal "card", ProfileView.last.source
    end
  end

  test "never your own view, never between blocked people, guests by visitor" do
    assert_nil ProfileViews.record!(viewed: @owner, viewer: @owner)
    MessageBlock.create!(blocker: @owner, blocked: @fan)
    assert_nil ProfileViews.record!(viewed: @owner, viewer: @fan)
    assert ProfileViews.record!(viewed: @owner, viewer: nil, guest_key: "v123")
    assert_nil ProfileViews.record!(viewed: @owner, viewer: nil, guest_key: "v123")
    assert_equal "Someone", ProfileView.last.label
  end

  test "a private profile or browsing privately: company, else field, else Someone" do
    @fan.profile.update!(public_profile: false)
    ProfileViews.record!(viewed: @owner, viewer: @fan)
    assert_equal "Someone in technology", ProfileView.last.label

    @fan.experiences.create!(title: "Engineer", organization: "Andela", start_on: 1.year.ago.to_date, current: true)
    travel 1.day do
      ProfileViews.record!(viewed: @owner, viewer: @fan.reload)
      assert_equal "Someone at Andela", ProfileView.last.label
    end

    quiet = create_member("quiet_quin")
    quiet.profile.update!(browse_privately: true)
    ProfileViews.record!(viewed: @owner, viewer: quiet)
    assert_equal "Someone", ProfileView.last.label
    assert_equal "Someone viewed your profile", ProfileView.anonymous_label(company: nil, field: nil) + " viewed your profile"
  end

  test "someone in your field: one note a day, in waking hours, and never names a private viewer" do
    @owner.profile.update!(industry: "Technology")
    noon = Time.utc(2026, 12, 23, 11)
    travel_to(noon) do
      ProfileViews.record!(viewed: @owner, viewer: @fan, now: noon)
      n = @owner.notifications.profile_viewed.last
      assert_equal "#{@fan.display_name} in technology viewed your profile", n.message
      other = create_member("other_ola")
      other.profile.update!(industry: "Technology", public_profile: false)
      ProfileViews.record!(viewed: @owner, viewer: other, now: noon)
      assert_equal 1, @owner.notifications.profile_viewed.count, "one a day"
    end
    travel_to(noon + 1.day + 12.hours) do # 00:00 Lagos
      late = create_member("late_lola")
      late.profile.update!(industry: "Technology")
      ProfileViews.record!(viewed: @owner, viewer: late, now: Time.current)
      assert_equal 1, @owner.notifications.profile_viewed.count, "not at night"
    end
    travel_to(noon + 2.days) do
      shy = create_member("shy_sade")
      shy.profile.update!(industry: "Technology", public_profile: false)
      ProfileViews.record!(viewed: @owner, viewer: shy, now: Time.current)
      n = @owner.notifications.profile_viewed.order(:created_at).last
      assert_nil n.actor
      assert_equal "Someone in technology viewed your profile", n.message
    end
  end

  test "Monday at 10 local: the week's count, only when 3 or more" do
    monday = Time.utc(2026, 12, 28, 9) # 10am Lagos
    3.times do |i|
      viewer = create_member("weekly_#{i}")
      viewer.profile.update!(city: cities(:lagos))
      ProfileView.create!(viewed: @owner, viewer: viewer, viewed_on: Date.new(2026, 12, 23), viewer_city: "Lagos")
    end
    quiet = create_member("few_views")
    ProfileView.create!(viewed: quiet, viewer: @fan, viewed_on: Date.new(2026, 12, 23))
    travel_to(monday) do
      assert_equal 0, ProfileViews.run_weekly!(monday - 1.hour)
      assert_equal 1, ProfileViews.run_weekly!(monday)
      assert_equal 0, ProfileViews.run_weekly!(monday), "once a week"
    end
    assert_equal "3 people viewed your profile this week, 3 from Lagos", @owner.notifications.profile_views_weekly.last.message
    assert_empty quiet.notifications.profile_views_weekly
  end

  test "alerts off in settings: none" do
    @owner.profile.update!(industry: "Technology")
    @owner.dismiss_card!(ProfileViews::OPT_OUT_KEY)
    travel_to(Time.utc(2026, 12, 23, 11)) { ProfileViews.record!(viewed: @owner, viewer: @fan, now: Time.current) }
    assert_empty @owner.notifications.profile_viewed
  end

  test "after 90 days only the daily totals are kept" do
    ProfileView.create!(viewed: @owner, viewer: @fan, viewed_on: 100.days.ago.to_date)
    ProfileView.create!(viewed: @owner, guest_key: "g", viewed_on: 100.days.ago.to_date)
    ProfileView.create!(viewed: @owner, viewer: @fan, viewed_on: 2.days.ago.to_date)
    ProfileViews.prune!
    assert_equal 1, ProfileView.where(viewed: @owner).count
    assert_equal 2, ProfileViewTotal.find_by(viewed: @owner).views_count
  end

  test "the come-back alert mentions profile views" do
    ProfileView.create!(viewed: @owner, viewer: @fan, viewed_on: Date.current)
    assert_equal "1 person viewed your profile", ProfileViews.highlight_for(@owner, 1.day.ago)["text"]
  end
end
