# frozen_string_literal: true

require "test_helper"

class NewBrethrenTest < ActiveSupport::TestCase
  setup do
    Rails.cache.clear
    @me = create_member("nbr_viewer")
    @me.update_column(:created_at, 2.months.ago)
  end

  def newcomer(name, joined: 1.day.ago, photo: true)
    create_member(name).tap do |user|
      user.update_column(:created_at, joined)
      user.profile.avatar.attach(io: StringIO.new(Rails.root.join("public/icon.png").binread), filename: "a.png", content_type: "image/png") if photo
    end
  end

  def people = NewBrethren.for(@me).map(&:user)

  test "members who joined this week with a photo, newest first" do
    older = newcomer("nbr_older", joined: 3.days.ago)
    newest = newcomer("nbr_newest", joined: 2.hours.ago)
    newcomer("nbr_no_photo", photo: false)
    newcomer("nbr_last_month", joined: 20.days.ago)

    assert_equal [ newest, older ], people
  end

  test "never the viewer, people they follow, dismissed, blocked, inactive or house accounts" do
    @me.update_column(:created_at, 1.day.ago)
    @me.profile.avatar.attach(io: StringIO.new(Rails.root.join("public/icon.png").binread), filename: "a.png", content_type: "image/png")
    followed = newcomer("nbr_followed")
    dismissed = newcomer("nbr_dismissed")
    blocked = newcomer("nbr_blocked")
    gone = newcomer("nbr_gone")
    house = newcomer(PeopleToFollow::HOUSE.first)
    welcome = newcomer("nbr_welcome")
    @me.follow(followed)
    @me.suggestion_dismissals.create!(dismissed_user: dismissed)
    MessageBlock.create!(blocker: blocked, blocked: @me)
    gone.update_column(:active, false)

    assert_equal [ welcome ], people
    assert_not_includes people, house
  end

  test "the line is their city when they show it, else when they joined" do
    lagos = newcomer("nbr_lagos", joined: 2.days.ago)
    lagos.profile.update!(location: "Lagos, Nigeria", city_visibility: :everyone)
    hidden = newcomer("nbr_hidden", joined: 2.days.ago)
    hidden.profile.update!(location: "Accra, Ghana", city_visibility: :only_me)

    lines = NewBrethren.for(@me).to_h { |tile| [ tile.user.username, tile.line ] }
    assert_equal "Lagos", lines["nbr_lagos"]
    assert_equal "Joined 2 days ago", lines["nbr_hidden"]
  end

  test "Say welcome goes to their newest breath, or a message when connected" do
    poster = newcomer("nbr_poster")
    breath = Post.create!(user: poster, kind: :breath, status: :published, content: "<div>Hello all</div>", published_at: 1.hour.ago)
    Post.create!(user: poster, kind: :breath, status: :published, content: "<div>Older, saved later</div>", published_at: 1.day.ago)
    friend = newcomer("nbr_friend")
    ConnectionRequest.new(sender: @me, receiver: friend, status: :accepted).save!(validate: false)

    tiles = NewBrethren.for(@me).index_by { |tile| tile.user.username }
    assert_equal breath.slug, tiles["nbr_poster"].welcome_post
    assert_not tiles["nbr_poster"].connected
    assert tiles["nbr_friend"].connected
  end

  test "closing the strip hides it for the week" do
    newcomer("nbr_someone")
    @me.dismiss_card!(NewBrethren.dismiss_key)
    assert_empty NewBrethren.for(@me)
  end
end
