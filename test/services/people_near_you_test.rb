# frozen_string_literal: true

require "test_helper"

# People near you: "just joined in your city" (one a day) and the Sunday
# roundup, three a week at most, never the same person twice, only people who
# chose to be found, never minors or blocked people.
class PeopleNearYouTest < ActiveSupport::TestCase
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @now = Time.utc(2026, 12, 23, 11) # noon in Lagos, a Wednesday
    @me = placed("lagos_local", cities(:lagos), created_at: @now - 60.days)
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  # Times count back from @now, not the real clock: "joined a day ago" must
  # stay before @now whatever day the suite runs.
  def placed(name, city, created_at: @now - 1.day, findable: true)
    create_member(name).tap do |user|
      user.update_columns(created_at: created_at)
      user.profile.update!(city: city, show_in_nearby: findable)
    end
  end

  test "someone who just joined in your city, once" do
    ada = placed("ada_new", cities(:lagos))
    ada.profile.update!(headline: "Product designer")
    travel_to(@now) do
      assert_equal 1, PeopleNearYou.run!(@now)
      alert = NearbyAlert.find_by(user: @me)
      assert_equal ada, alert.subject
      assert_equal "#{ada.display_name} (Product designer) just joined Brethreign in Lagos. Say hello 👋", alert.message
      assert_equal "/u/ada_new", alert.path
      n = @me.notifications.people_near_you.last
      assert_equal alert.message, n.message
    end
    travel_to(@now + 1.day) { assert_equal 0, PeopleNearYou.run!(@now + 1.day), "never the same person twice" }
  end

  test "only at noon in their own time zone" do
    placed("ada_new", cities(:lagos))
    travel_to(@now + 3.hours) { assert_equal 0, PeopleNearYou.run!(@now + 3.hours) }
  end

  test "not for people who didn't choose to be found, other cities, minors or blocked people" do
    placed("hidden_hal", cities(:lagos), findable: false)
    placed("far_fran", cities(:toronto))
    kid = placed("young_yemi", cities(:lagos))
    kid.profile.update_columns(birth_year: 2012)
    blocked = placed("blocked_bea", cities(:lagos))
    MessageBlock.create!(blocker: @me, blocked: blocked)
    travel_to(@now) { PeopleNearYou.run!(@now) }
    assert_empty NearbyAlert.where(user: @me), "nobody I may hear about"
    assert_empty NearbyAlert.where(user: kid), "minors get none"
    assert_empty NearbyAlert.where(subject: kid), "minors never appear"
    assert_empty NearbyAlert.where(user: blocked, subject: @me)
  end

  test "switched off in settings: nothing" do
    placed("ada_new", cities(:lagos))
    @me.dismiss_card!(PeopleNearYou::OPT_OUT_KEY)
    travel_to(@now) { assert_equal 0, PeopleNearYou.run!(@now) }
  end

  test "one a day, three a week" do
    6.times { |i| placed("joiner_#{i}", cities(:lagos), created_at: @now + i.days - 1.hour) }
    travel_to(@now) do
      PeopleNearYou.run!(@now, hourly: false)
      PeopleNearYou.run!(@now + 2.hours, hourly: false)
    end
    assert_equal 1, NearbyAlert.where(user: @me).count, "one a day"
    5.times do |i|
      t = @now + (i + 1).days
      travel_to(t) { PeopleNearYou.run!(t, hourly: false) }
    end
    assert_equal 3, NearbyAlert.where(user: @me).count, "three a week"
  end

  test "the Sunday roundup counts the week's joiners you weren't told about" do
    sunday = Time.utc(2026, 12, 27, 11)
    @me.profile.update!(industry: "Technology")
    a = placed("week_one", cities(:lagos), created_at: @now - 4.days)
    b = placed("week_two", cities(:lagos), created_at: @now - 5.days)
    a.profile.update!(industry: "Technology")
    [ a, b ].each { |u| u.update_columns(created_at: sunday - 4.days) }
    travel_to(sunday) do
      assert_equal 1, PeopleNearYou.run!(sunday)
      alert = NearbyAlert.find_by(user: @me, kind: "roundup")
      assert_equal "2 people near you joined Brethreign this week, including 1 who works in technology. See who", alert.message
      assert_equal "/people/suggested?tab=near", alert.path
    end
  end

  test "the best match leads: mutual brethren first" do
    friend = placed("old_friend", cities(:lagos), created_at: @now - 90.days)
    ConnectionRequest.new(sender: @me, receiver: friend, status: :accepted).save!(validate: false)
    plain = placed("plain_paul", cities(:lagos))
    knows = placed("knows_kemi", cities(:lagos))
    ConnectionRequest.new(sender: friend, receiver: knows, status: :accepted).save!(validate: false)
    travel_to(@now) do
      PeopleNearYou.run!(@now)
      alert = NearbyAlert.find_by(user: @me)
      assert_equal knows, alert.subject
      assert_match(/You have 1 mutual brother or sister/, alert.message)
    end
    assert plain
  end
end
