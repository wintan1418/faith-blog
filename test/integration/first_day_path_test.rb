# frozen_string_literal: true

require "test_helper"

# The first-day path on the feed for someone in their first week.
class FirstDayPathTest < ActionDispatch::IntegrationTest
  PNG = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @user = create_member("fresh_face")
    @room = Room.create!(name: "First Day Room", description: "x")
    sign_in @user
  end

  teardown { ENV.delete("AI_MODERATION_STUB") }

  def follow_five
    5.times { |i| @user.follow(create_member("friend_#{i}")) }
  end

  test "a new member sees five steps and not the other first-step cards" do
    get feed_path

    assert_select "[data-testid=first-day-path]" do
      assert_select ".fdp-step", 5
      assert_select ".fdp-step.is-done", 0
      assert_select ".fdp-step.is-next[data-step=photo]"
      assert_select ".fdp-kicker", text: /0 of 5 done/
    end
    assert_select "#onboarding_checklist", 0
    assert_select ".eng-hello", 0
  end

  test "a step done since the last look pops once" do
    get feed_path
    @user.profile.update!(headline: "Nurse in Houston")

    get feed_path
    assert_select ".fdp-step[data-step=headline].is-done.is-fresh"

    get feed_path
    assert_select ".fdp-step[data-step=headline].is-done"
    assert_select ".fdp-step.is-fresh", 0
  end

  test "following counts towards five" do
    2.times { |i| @user.follow(create_member("early_#{i}")) }
    @user.profile.update!(headline: "Designer")
    @user.profile.avatar.attach(io: StringIO.new(PNG), filename: "me.png", content_type: "image/png")

    get feed_path
    assert_select ".fdp-step.is-next[data-step=follow] .fdp-hint", text: /You follow 2 of 5/
  end

  test "all five done celebrates with the Brethren Card until closed" do
    @user.profile.update!(headline: "Designer in Lagos")
    @user.profile.avatar.attach(io: StringIO.new(PNG), filename: "me.png", content_type: "image/png")
    follow_five
    Post.create!(user: @user, room: @room, title: "Hello", content: "Hi everyone", status: :published, moderation_status: :approved)
    RoomMembership.create!(user: @user, room: @room)

    get feed_path
    assert_select "[data-testid=first-day-done]" do
      assert_select "a[href='#{card_path(@user.username)}']", text: "See your Brethren Card"
      assert_select ".fdp-spark", 12
    end

    get feed_path
    assert_select "[data-testid=first-day-done][data-onboarding-key-value='fc:#{FirstDayPath::DONE_KEY}']"

    @user.dismiss_card!(FirstDayPath::DONE_KEY)
    get feed_path
    assert_select "[data-testid=first-day-done]", 0
    assert_select "[data-testid=first-day-path]", 0
  end

  test "hidden on the account, or after the first week, it doesn't show" do
    @user.dismiss_card!(FirstDayPath::HIDE_KEY)
    get feed_path
    assert_select ".fdp", 0

    other = create_member("week_two")
    other.update_columns(created_at: 8.days.ago)
    sign_in other
    get feed_path
    assert_select ".fdp", 0
  end

  test "the hide button remembers the path's key" do
    get feed_path
    assert_select ".fdp[data-onboarding-key-value='fc:#{FirstDayPath::HIDE_KEY}'] button[data-action='click->onboarding#dismiss']"
  end
end
