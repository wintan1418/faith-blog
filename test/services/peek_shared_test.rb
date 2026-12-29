# frozen_string_literal: true

require "test_helper"

# The back of the profile card: true things two members have in common.
class PeekSharedTest < ActiveSupport::TestCase
  setup do
    @me = create_member("ps_me")
    @them = create_member("ps_them")
    @other = create_member("ps_other")
  end

  def shared = PeekShared.between(@me, @them).items
  def kinds = shared.map(&:kind)
  def sentence(kind) = shared.find { |i| i.kind == kind }&.then { |i| "#{i.before}#{i.strong}#{i.after}" }

  test "nothing in common gives nothing, and your own card shares nothing" do
    assert_empty shared
    assert_empty PeekShared.between(@me, @me).items
  end

  test "a community and rooms you're both in, not ones only one of you is in" do
    church = Community.create!(name: "Wintech", owner: @other, kind: "workplace")
    alone = Community.create!(name: "Only Mine", owner: @other, kind: "group")
    [ @me, @them ].each { |u| CommunityMembership.create!(community: church, user: u) }
    CommunityMembership.create!(community: alone, user: @me)

    rooms = %w[Testimonies Questions].map { |n| Room.create!(name: n, description: "x", room_type: :general, is_public: true) }
    rooms.each { |r| [ @me, @them ].each { |u| RoomMembership.create!(room: r, user: u) } }

    assert_equal "You're both in Wintech", sentence(:community)
    assert_match(/\AYou're both in (Testimonies|Questions) and 1 more room\z/, sentence(:room))
  end

  test "a match against each other this week, else the same game played on your own" do
    GameAttempt.create!(user: @me, kind: :verse_memory, score: 3, max_score: 5)
    GameAttempt.create!(user: @them, kind: :verse_memory, score: 4, max_score: 5)
    GameAttempt.create!(user: @them, kind: :chess_puzzle, score: 1, max_score: 1)
    assert_equal "You both played Verse Memory this week", sentence(:game)

    QuizDuel.create!(host: @me, guest: @them, game: "pic_word", status: :finished)
    assert_equal "You played 4 Pics 1 Word together this week", sentence(:game)
  end

  test "games from before this week don't count" do
    travel_to 2.weeks.ago do
      GameAttempt.create!(user: @me, kind: :bible_quiz, score: 3, max_score: 5)
      GameAttempt.create!(user: @them, kind: :bible_quiz, score: 4, max_score: 5)
    end
    assert_not_includes kinds, :game
  end

  test "21 Days Together: the same day, or both doing it" do
    TogetherDay.create!(user: @me, year: Together::YEAR, day: 1, how: "auto", done_at: Time.current)
    assert_not_includes kinds, :together, "only one of you is doing it"

    TogetherDay.create!(user: @them, year: Together::YEAR, day: 1, how: "manual", done_at: Time.current)
    assert_equal "You're both on Day 1 of 21 Days Together", sentence(:together)

    TogetherDay.create!(user: @them, year: Together::YEAR, day: 2, how: "manual", done_at: Time.current)
    assert_equal "You're both doing 21 Days Together", sentence(:together)
  end

  test "the same prayer request this week, and an anonymous one keeps its author hidden" do
    request = Post.create!(user: @other, kind: :breath, status: :published, content: "Pray for my new job please")
    PrayerIntercession.create!(user: @me, post: request)
    assert_not_includes kinds, :prayer, "only you prayed"

    PrayerIntercession.create!(user: @them, post: request)
    assert_equal "You both prayed for ps_other's request this week", sentence(:prayer)

    request.update_columns(anonymous: true)
    assert_equal "You both prayed for the same request this week", sentence(:prayer)
  end

  test "the same town, only when they let you see it" do
    city = cities(:lagos)
    @me.profile.update!(city: city, location: "Lagos", country_code: "NG")
    @them.profile.update!(city: city, location: "Lagos", country_code: "NG")
    assert_equal "You're both in #{city.name}", sentence(:place)

    @them.profile.update!(city_visibility: :only_me)
    assert_not_includes kinds, :place
  end

  test "the same country when the towns differ" do
    @me.profile.update!(city: cities(:lagos), location: "Lagos", country_code: "NG")
    @them.profile.update!(city: cities(:akure), location: "Akure", country_code: "NG")
    assert_equal "You're both in Nigeria", sentence(:place)
  end

  test "never more than four" do
    church = Community.create!(name: "Wintech", owner: @other, kind: "workplace")
    room = Room.create!(name: "Testimonies", description: "x", room_type: :general, is_public: true)
    request = Post.create!(user: @other, kind: :breath, status: :published, content: "Pray for my exams this week")
    [ @me, @them ].each do |u|
      CommunityMembership.create!(community: church, user: u)
      RoomMembership.create!(room: room, user: u)
      GameAttempt.create!(user: u, kind: :bible_quiz, score: 1, max_score: 5)
      TogetherDay.create!(user: u, year: Together::YEAR, day: 1, how: "auto", done_at: Time.current)
      PrayerIntercession.create!(user: u, post: request)
      u.profile.update!(country_code: "GH")
    end

    assert_equal %i[community room game together], kinds
  end
end
