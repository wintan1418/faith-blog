# frozen_string_literal: true

require "test_helper"

# "Find your people": a new member's first follows, one tap each.
class PeopleToFollowTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @founder = User.find_by(username: "wintan") || create_member("wintan")
    @inviter = create_member("ptf_inviter")
    @me = create_member("ptf_new", invited_by_id: @inviter.id, welcomed_at: Time.current, tour_completed_at: Time.current)
    @breather = create_member("ptf_breather")
    @breather.create_profile! unless @breather.profile
    @breather.profile.avatar.attach(io: StringIO.new(file_fixture_or_png), filename: "a.png", content_type: "image/png")
    2.times { |i| Post.create!(user: @breather, title: "Breath #{i}", content: "Something good today #{i}", status: :published, published_at: 1.hour.ago) }
  end

  test "the picks start with the inviter and the founder, then people breathing lately" do
    picks = PeopleToFollow.for(@me)
    assert_equal [ @inviter, @founder ], picks.first(2).map(&:user)
    assert_equal "Invited you", picks.first.reason
    assert_includes picks.map(&:user), @breather
    assert_not_includes picks.map(&:user), @me
  end

  test "quiet and new members take turns with the busiest breathers" do
    quiet = create_member("ptf_quiet_new")
    quiet.profile.avatar.attach(io: StringIO.new(file_fixture_or_png), filename: "a.png", content_type: "image/png")
    popular = create_member("ptf_popular")
    popular.profile.avatar.attach(io: StringIO.new(file_fixture_or_png), filename: "a.png", content_type: "image/png")
    3.times { |i| create_member("ptf_fan_#{i}").follow(popular) }
    settled = create_member("ptf_settled", last_seen_at: 2.days.ago)
    settled.update_column(:created_at, 2.months.ago)
    settled.profile.avatar.attach(io: StringIO.new(file_fixture_or_png), filename: "a.png", content_type: "image/png")

    picks = PeopleToFollow.for(@me, limit: 12)
    reasons = picks.to_h { |p| [ p.user.username, p.reason ] }
    assert_equal "Breathing this week", reasons["ptf_breather"]
    assert_equal "New to Brethreign", reasons["ptf_quiet_new"]
    assert_equal "Say hello", reasons["ptf_settled"]
    assert_not reasons.key?("ptf_popular"), "three followers is not quiet, and they haven't breathed"
    users = picks.map(&:user)
    assert_equal users.index(@breather) + 1, users.index(quiet), "the quiet ones take turns with the busy ones"
  end

  test "people already followed, blocked or house accounts are never suggested" do
    @me.follow(@inviter)
    house = create_member("brethreign_stories")
    Post.create!(user: house, title: "A story", content: "An anonymous story", status: :published, published_at: 1.hour.ago)
    users = PeopleToFollow.for(@me).map(&:user)
    assert_not_includes users, @inviter
    assert_not_includes users, house
  end

  test "the card shows near the top of the feed until three follows, and Follow is one tap" do
    sign_in @me
    get feed_path
    assert_select "[data-testid=people-to-follow] .ptf-follow", minimum: 2

    post people_to_follow_path(user_id: @inviter.id), as: :turbo_stream
    assert_response :success
    assert @me.following?(@inviter)
    assert_match "Following", response.body

    [ @founder, @breather ].each { |person| @me.follow(person) }
    assert_not PeopleToFollow.wanted?(@me.reload)
    get feed_path
    assert_select "[data-testid=people-to-follow]", 0
  end

  test "Follow all follows everyone on the card at once" do
    sign_in @me
    post people_to_follow_all_path, params: { user_ids: [ @inviter.id, @founder.id, @breather.id ] }, as: :turbo_stream
    assert_response :success
    assert_equal 3, @me.active_follows.count
    assert_match "You now follow 3 people", response.body
  end

  test "closing the card keeps it away" do
    @me.dismiss_card!(PeopleToFollow::DISMISS_KEY)
    assert_not PeopleToFollow.wanted?(@me)
  end

  private

  def file_fixture_or_png
    Rails.root.join("public/icon.png").binread
  end
end
