# frozen_string_literal: true

require "test_helper"

class PostFounderAnonymousTest < ActiveSupport::TestCase
  setup { ENV["AI_MODERATION_STUB"] = "1" }

  def make_user(username, role: :member)
    User.create!(username: username, email: "#{username}@example.com",
                 password: "password123", password_confirmation: "password123", role: role)
  end

  def breath(user, anonymous:)
    Post.create!(user: user, content: "Something on my mind.", status: :published, anonymous: anonymous)
  end

  test "the founder's anonymous breath belongs to the house stories account" do
    house = make_user("brethreign_stories")
    founder = make_user("founder_anon", role: :super_admin)

    post = breath(founder, anonymous: true)
    assert_equal house.id, post.user_id

    comment = Comment.create!(post: post, user: founder, content: "Interesting, tell us more.")
    assert_not comment.masked_author?, "the founder's comment must read as any member's"
  end

  test "named breaths, and other members' anonymous breaths, stay with their author" do
    make_user("brethreign_stories")
    founder = make_user("founder_named", role: :super_admin)
    member = make_user("member_anon")

    assert_equal founder.id, breath(founder, anonymous: false).user_id
    assert_equal member.id, breath(member, anonymous: true).user_id
  end

  test "without a house account the breath stays with the founder" do
    founder = make_user("founder_alone", role: :super_admin)
    assert_equal founder.id, breath(founder, anonymous: true).user_id
  end
end
