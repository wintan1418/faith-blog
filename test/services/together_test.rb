# frozen_string_literal: true

require "test_helper"

# 21 Days Together: the days, the Lagos-date maths, the checks that tick a
# day off, the morning post and alerts, the evening nudge and the badges.
class TogetherTest < ActiveSupport::TestCase
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @owner = create_member("brethreign_owner")
    @page = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    @page.memberships.find_or_initialize_by(user: @owner).update!(role: :owner, status: :active, accepted_at: Time.current)
    @me = create_member("together_me")
    @friend = create_member("together_friend")
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  def breath(user, text) = Post.create!(user: user, kind: :breath, status: :published, content: text)

  test "21 days in the founders' order, each with a check, a button and a share line" do
    assert_equal 21, Together.days.size
    assert_equal "Start with God: what are you trusting Him for this year?", Together.day(1).title
    assert_equal "Follow and/or connect with 5 people", Together.day(3).title
    assert_equal "Show up at Friday Night Live and say hi", Together.day(8).title
    assert Together.day(8).date.friday?, "Friday Night Live falls on a Friday"
    assert_equal "Look back and breathe", Together.day(21).title
    Together.days.each do |d|
      assert(d.check == "manual" || Together::CHECKS.key?(d.check), "day #{d.number} has a known check")
      assert Together.path_for(d, user: @me).start_with?("/"), "day #{d.number} has a button"
      assert_not_includes d.share + d.why + d.title, "—", "no em dashes"
    end
  end

  test "days follow the Lagos date, 1 to 21 January" do
    assert_equal 0, Together.day_today(Date.new(2026, 12, 31))
    assert_equal 1, Together.day_today(Date.new(2027, 1, 1))
    assert_equal 21, Together.day_today(Date.new(2027, 1, 21))
    assert_equal 0, Together.day_today(Date.new(2027, 1, 22))
    travel_to(Time.utc(2026, 12, 31, 23, 30)) { assert_equal 1, Together.day_today, "already 1 January in Lagos" }
    assert_equal 21, Together.open_through(Date.new(2027, 2, 1))
    assert_equal 3, Together.streak([ 1, 2, 3 ], 4), "today still open"
    assert_equal 2, Together.streak([ 1, 3, 4 ], 4)
  end

  test "doing the thing ticks the day off, once" do
    travel_to(Time.utc(2027, 1, 4, 12)) do
      breath(@me, "Trusting God for a steady heart this year")
      friends = Array.new(5) { |i| create_member("t_friend_#{i}") }
      friends.first(3).each { |f| Follow.create!(follower: @me, following: f) }
      friends.last(2).each { |f| ConnectionRequest.new(sender: @me, receiver: f).save!(validate: false) }
      quiet = breath(@friend, "Anyone else starting a new job this month?")
      Comment.create!(user: @me, post: quiet, content: "Yes, starting on Monday. Praying for you")

      assert_equal [ 1, 3, 4 ], Together.sync!(@me, upto: 4)
      assert_equal [ 1, 3, 4 ], Together.done_days(@me)
      assert_empty Together.sync!(@me, upto: 4), "nothing new the second time"
      assert_equal "auto", TogetherDay.find_by(user: @me, day: 1).how
    end
  end

  test "a few words count as a reply; one word doesn't" do
    travel_to(Time.utc(2027, 1, 4, 12)) do
      post = breath(@friend, "Big news today")
      Comment.create!(user: @me, post: post, content: "Amen")
      assert_not Together.today_done!(@me, 4)
      Comment.create!(user: @me, post: post, content: "So happy for you, well done")
      assert Together.today_done!(@me, 4)
    end
  end

  test "the hashtag days need #21DaysTogether in the breath" do
    travel_to(Time.utc(2027, 1, 2, 12)) do
      breath(@me, "Hi, I'm a designer in Accra")
      assert_not Together.today_done!(@me, 2)
      breath(@me, "Hi, I'm a designer in Accra #21DaysTogether")
      assert_not Together.today_done!(@me, 2), "Day 2 also needs a profile photo"
      add_photo(@me)
      assert Together.today_done!(@me, 2)
    end
  end

  def add_photo(user)
    user.profile.avatar.attach(io: File.open(Dir[Rails.root.join("test/fixtures/files/*.{png,jpg}")].first),
                               filename: "me.png", content_type: "image/png")
  end

  test "Day 2 starts with the photo, then the introduction" do
    day = Together.day(2)
    assert_equal "Add your photo and introduce yourself", day.title
    travel_to(Time.utc(2027, 1, 2, 12)) do
      assert_equal "Add your photo", Together.button_for(day, user: @me)
      assert_includes Together.path_for(day, user: @me), "/settings/profile"
      assert_equal [ false, false ], Together.steps(@me, day).map { |s| s[:done] }
      add_photo(@me)
      assert_equal "Write your intro", Together.button_for(day, user: @me)
      assert_includes Together.path_for(day, user: @me), "/posts/new"
      assert_equal [ true, false ], Together.steps(@me, day).map { |s| s[:done] }
      assert_nil Together.steps(@me, Together.day(3))
    end
  end

  test "first reply only counts when nobody else answered first" do
    travel_to(Time.utc(2027, 1, 15, 12)) do
      answered = breath(@friend, "Long week")
      Comment.create!(user: create_member("early_bird"), post: answered, content: "Hang in there friend")
      Comment.create!(user: @me, post: answered, content: "Praying it gets better")
      assert_not Together.today_done!(@me, 15)
      quiet = breath(@friend, "First day at the new school")
      Comment.create!(user: @me, post: quiet, content: "You will do great today")
      assert Together.today_done!(@me, 15)
    end
  end

  test "a missed day can still be done later" do
    travel_to(Time.utc(2027, 1, 6, 12)) do
      breath(@me, "Late but here")
      assert_includes Together.sync!(@me, upto: 6), 1
    end
  end

  test "manual days never tick themselves" do
    travel_to(Time.utc(2027, 1, 12, 12)) do
      assert_not_includes Together.sync!(@me, upto: 12), 9
      assert_not_includes Together.sync!(@me, upto: 12), 12
    end
  end

  test "the morning post and alert, once a day, honouring the opt-out" do
    quiet = create_member("together_quiet")
    quiet.dismiss_card!(Together::OPT_OUT_KEY)
    travel_to(Time.utc(2027, 1, 3, 5)) do
      post = Together.morning!
      assert_equal @page, post.page
      assert_equal "21 Days Together · Day 3: Follow and/or connect with 5 people", post.title
      assert_includes post.content.to_s, "brethreign.com/together"
      alerts = Notification.where(notification_type: :together_day, notifiable: post)
      assert alerts.exists?(user: @me)
      assert_not alerts.exists?(user: quiet), "opted out"
      assert_no_difference("Notification.count") { assert_equal post, Together.morning! }
      n = alerts.find_by(user: @me)
      assert_equal "🤝 Day 3 of 21 Days Together: Follow and/or connect with 5 people", n.message_text(emoji: true)
      assert_equal "/together#today", n.target_path
    end
    travel_to(Time.utc(2026, 12, 31, 5)) { assert_nil Together.morning!, "not before 1 January" }
  end

  test "Day 1 morning clears admin preview rows and badges from before launch" do
    travel_to(Time.utc(2026, 12, 29, 12)) do
      Together.mark!(@me, 9, how: "manual")
      UserBadge.create!(user: @me, slug: "together_7", awarded_at: Time.current)
    end
    travel_to(Time.utc(2027, 1, 1, 5)) do
      Together.mark!(@friend, 1, how: "manual")
      Together.morning!
      assert_empty Together.done_days(@me)
      assert_not UserBadge.exists?(user: @me, slug: "together_7")
      assert_equal [ 1 ], Together.done_days(@friend).to_a
    end
  end

  test "the evening nudge goes only to people taking part who haven't done today" do
    travel_to(Time.utc(2027, 1, 3, 5)) { Together.morning! }
    travel_to(Time.utc(2027, 1, 3, 17)) do
      waiting = create_member("together_waiting")
      Together.mark!(waiting, 1, how: "manual")
      Together.mark!(@friend, 1, how: "manual")
      Together.mark!(@friend, 3, how: "auto")
      Together.evening!
      nudged = Notification.where(notification_type: :together_nudge).pluck(:user_id)
      assert_includes nudged, waiting.id
      assert_not_includes nudged, @friend.id, "already done today"
      assert_not_includes nudged, @me.id, "never joined"
      assert_no_difference("Notification.count") { Together.evening! }
    end
  end

  test "a week in, and all 21, earn badges" do
    1.upto(7) { |d| Together.mark!(@me, d, how: "manual") }
    UserBadge.check!(@me)
    assert UserBadge.exists?(user: @me, slug: "together_7")
    assert_not UserBadge.exists?(user: @me, slug: "together_21")
    8.upto(21) { |d| Together.mark!(@me, d, how: "manual") }
    UserBadge.check!(@me)
    assert UserBadge.exists?(user: @me, slug: "together_21")
  end
end
