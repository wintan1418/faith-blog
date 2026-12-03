# frozen_string_literal: true

require "test_helper"

class WeeklyDigestMailerTest < ActionMailer::TestCase
  setup do
    @user = User.create!(
      username: "digest_user",
      email: "digest@example.com",
      password: "Password!1",
      password_confirmation: "Password!1"
    )
  end

  test "renders subject + greeting + unsubscribe link" do
    mail = WeeklyDigestMailer.with(user: @user).weekly_digest
    assert_match(/Brethreign/i, mail.subject)
    assert_equal [ @user.email ], mail.to

    text = mail.text_part.body.to_s
    html = mail.html_part.body.to_s
    assert_match(/Hi #{@user.display_name}/i, text)
    assert_match(/Hi #{@user.display_name}/i, html)
    assert_match(/email\/unsubscribe\/weekly-digest/, text)
    assert_match(/email\/unsubscribe\/weekly-digest/, html)
  end

  test "includes new followers, badges, and answered prayers from the week" do
    ENV["AI_MODERATION_STUB"] = "1"
    follower = User.create!(username: "digest_fan", email: "fan@example.com",
                            password: "Password!1", password_confirmation: "Password!1")
    follower.active_follows.create!(following: @user)

    UserBadge.create!(user: @user, slug: "first_breath", awarded_at: 1.day.ago)

    room = Room.create!(name: "Digest Room", description: "x")
    prayer = Post.create!(user: @user, room: room, title: "Please pray",
                          content: "A need", status: :published, moderation_status: :approved,
                          prayer_status: :prayer_answered, prayer_answered_at: 1.day.ago,
                          published_at: 3.days.ago)
    PrayerIntercession.create!(user: follower, post: prayer)

    mail = WeeklyDigestMailer.with(user: @user).weekly_digest
    html = mail.html_part.body.to_s
    text = mail.text_part.body.to_s

    assert_match(/New brethren/i, html)
    assert_match(/digest_fan/i, html)
    assert_match(/Milestones you earned/i, html)
    assert_match(/Prayers answered this week/i, html)
    assert_match(/Your prayer/i, html)
    assert_match(/Milestones you earned/i, text)
    assert_match(/Prayers answered this week/i, text)
  ensure
    ENV.delete("AI_MODERATION_STUB")
  end

  test "is skipped when the user has email notifications disabled" do
    @user.update_column(:email_notifications_enabled, false)
    mail = WeeklyDigestMailer.with(user: @user).weekly_digest
    # ActionMailer::MessageDelivery wraps an empty Mail::Message when the
    # action returned without calling `mail`. Check there's no recipient.
    assert_nil mail.to
  end
  test "only shows posts the public feed would show: no blocked, private-profile or private-room posts" do
    ENV["AI_MODERATION_STUB"] = "1"
    good_author    = create_member("digest_good")
    private_author = create_member("digest_hidden")
    private_author.create_profile! unless private_author.profile
    private_author.profile.update!(public_profile: false)
    [ good_author, private_author ].each { |a| @user.active_follows.create!(following: a) }
    private_room = Room.create!(name: "Inner Room", description: "x", is_public: false)

    shared = { content: "A word", status: :published, published_at: 2.days.ago, moderation_status: :approved }
    normal  = Post.create!(user: good_author, title: "Visible normal breath", **shared)
    blocked = Post.create!(user: good_author, title: "Blocked breath", **shared)
    blocked.update_columns(moderation_status: Post.moderation_statuses[:blocked])
    hidden  = Post.create!(user: private_author, title: "Private profile breath", **shared)
    roomed  = Post.create!(user: good_author, room: private_room, title: "Private room breath", **shared)

    answered = shared.merge(prayer_status: :prayer_answered, prayer_answered_at: 1.day.ago)
    Post.create!(user: good_author, title: "Answered visible", **answered)
    Post.create!(user: private_author, title: "Answered hidden", **answered)

    pending = shared.merge(prayer_status: :prayer_pending)
    open_ok  = Post.create!(user: good_author, title: "Open prayer visible", **pending)
    open_bad = Post.create!(user: private_author, title: "Open prayer hidden", **pending)
    [ open_ok, open_bad, blocked, hidden, roomed ].each { |p| PrayerIntercession.create!(user: @user, post: p) }

    mailer = WeeklyDigestMailer.new
    mailer.instance_variable_set(:@range, WeeklyDigestMailer::WINDOW.ago.beginning_of_day..Time.current)

    top = mailer.send(:top_breaths_for, @user).map(&:title)
    assert_includes top, normal.title
    assert_not_includes top, blocked.title
    assert_not_includes top, hidden.title
    assert_not_includes top, roomed.title

    assert_equal [ "Answered visible" ], mailer.send(:answered_in_circle_for, @user).map(&:title)

    open = mailer.send(:open_prayers_for, @user).map(&:title)
    assert_equal [ "Open prayer visible" ], open

    html = WeeklyDigestMailer.with(user: @user).weekly_digest.html_part.body.to_s
    assert_includes html, normal.title
    [ blocked, hidden, roomed, open_bad ].each { |p| assert_not_includes html, p.title }
  ensure
    ENV.delete("AI_MODERATION_STUB")
  end
end
