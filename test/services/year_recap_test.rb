# frozen_string_literal: true

require "test_helper"

class YearRecapTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(username: "recapper", email: "recapper@example.com", password: "Pw-#{SecureRandom.hex(8)}")
    @friend = User.create!(username: "recapfriend", email: "recapfriend@example.com", password: "Pw-#{SecureRandom.hex(8)}")
    @in_year = Time.zone.local(2026, 6, 1, 12)
    @shared = { content: "A word", status: :published, moderation_status: :approved }
  end

  def recap = YearRecap.new(@user, 2026)

  test "counts named breaths of the year only" do
    Post.create!(user: @user, title: "Hello everyone", published_at: @in_year, **@shared)
    Post.create!(user: @user, title: "Later", published_at: @in_year + 1.day, **@shared)
    Post.create!(user: @user, title: "Secret", anonymous: true, published_at: @in_year, **@shared)
    Post.create!(user: @user, title: "Last year", published_at: Time.zone.local(2025, 6, 1), **@shared)

    assert_equal 2, recap.breaths
    assert_equal Date.new(2026, 6, 1), recap.first_breath.date
    assert_equal "Hello everyone", recap.first_breath.words
  end

  test "counts who prayed over their prayer requests, not themselves" do
    prayer = Post.create!(user: @user, title: "Please pray", prayer_status: :prayer_answered,
                          prayer_answered_at: @in_year, published_at: @in_year, created_at: @in_year, **@shared)
    PrayerIntercession.create!(user: @friend, post: prayer)
    PrayerIntercession.create!(user: @user, post: prayer)

    assert_equal 1, recap.prayer_requests
    assert_equal 1, recap.answered
    assert_equal 1, recap.prayed_by
    assert_equal 0, recap.stats.still_praying
  end

  test "an empty year has nothing to tell, but still has verses and a type" do
    assert_not recap.worth_telling?
    assert_equal 3, recap.verses.size
    assert recap.verses.all? { |v| v.text.present? }
    assert_includes YearRecap::BreathType.all, recap.breath_type
  end

  test "the type follows what they did most" do
    5.times { |i| Post.create!(user: @user, title: "Breath #{i}", published_at: @in_year, **@shared) }
    assert_equal "The Storyteller", recap.breath_type.name
  end
end
