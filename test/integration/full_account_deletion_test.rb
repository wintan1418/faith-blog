# frozen_string_literal: true

require "test_helper"

# Deleting an account must remove everything the member made, whatever they
# touched. Every foreign key that points at users (or at their posts) has to be
# covered by a dependent association or an ON DELETE rule, or the delete
# raises ActiveRecord::InvalidForeignKey (a 500, and the account stays).
class FullAccountDeletionTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @leaver = create_member("leaver")
    @friend = create_member("leaver_friend")
    @other  = create_member("leaver_other")
    busy_life_for(@leaver)
  end

  teardown { ENV.delete("AI_MODERATION_STUB") }

  def published(user, title, **attrs)
    Post.create!({ user: user, title: title, content: "Words", status: :published, moderation_status: :approved,
                   published_at: 1.hour.ago }.merge(attrs))
  end

  # A member who has done a bit of everything, with other people reacting to it.
  def busy_life_for(me)
    mine = published(me, "My breath", prayer_status: :prayer_pending)
    theirs = published(@friend, "Friend's breath")
    published(@other, "Quoting", quoted_post: mine)

    # Others on my post, me on theirs.
    their_comment = Comment.create!(user: @friend, post: mine, content: "Amen to this")
    my_comment = Comment.create!(user: me, post: theirs, content: "So true")
    Comment.create!(user: @other, post: theirs, parent_comment: my_comment, content: "Agreed")
    Like.create!(user: @friend, likeable: mine, reaction_type: :amen)
    Like.create!(user: me, likeable: theirs, reaction_type: :amen)
    Like.create!(user: me, likeable: their_comment, reaction_type: :amen)
    Bookmark.create!(user: @friend, post: mine)
    Bookmark.create!(user: me, post: theirs)
    Reshare.create!(user: @friend, post: mine)
    Reshare.create!(user: me, post: theirs)
    PrayerIntercession.create!(user: @friend, post: mine)

    me.follow(@friend)
    @friend.follow(me)
    room = Room.create!(name: "Leaver Room", description: "x")
    RoomMembership.create!(user: me, room: room)
    MessageBlock.create!(blocker: me, blocked: @other)

    chat = Conversation.find_or_create_between!(me, @friend)
    hello = chat.messages.create!(sender: me, body: "Hello friend")
    chat.messages.create!(sender: @friend, body: "Hello back", reply_to: hello)

    circle = Community.create!(owner: me, name: "Leaver circle")
    circle.community_memberships.create!(user: me, role: :owner)
    circle.community_memberships.create!(user: @friend)
    prayer = CommunityPrayer.create!(community: circle, user: @friend, title: "Pray for exams")
    CommunityPrayerAmen.create!(community_prayer: prayer, user: me)

    # The two that crashed deletion on production.
    GratitudeEntry.create!(user: me, year: Gratitude.year - 1, day: 1, body: "Thankful for family", post: mine)
    PathwayProgress.create!(user: me, pathway: Pathways.slugs.first, stage: 1)

    Notification.create!(user: me, actor: @friend, notifiable: mine, notification_type: :prayer_joined)
    Notification.create!(user: @friend, actor: me, notifiable: theirs, notification_type: :prayer_joined)
  end

  test "a member with a full history can delete their account" do
    assert GratitudeEntry.exists?(user: @leaver)
    assert PathwayProgress.exists?(user: @leaver)
    sign_in @leaver

    delete settings_account_path, params: { confirm_username: @leaver.username }

    assert_redirected_to root_path
    assert_not User.exists?(@leaver.id)
    assert_not Post.exists?(user_id: @leaver.id)
    assert_not Comment.exists?(user_id: @leaver.id)
    assert_not GratitudeEntry.exists?(user_id: @leaver.id)
    assert_not PathwayProgress.exists?(user_id: @leaver.id)
    assert_not Message.exists?(sender_id: @leaver.id)
    assert_not Follow.where(follower_id: @leaver.id).or(Follow.where(following_id: @leaver.id)).exists?
    assert_not Notification.where(user_id: @leaver.id).or(Notification.where(actor_id: @leaver.id)).exists?
    # Other members keep their own things.
    assert User.exists?(@friend.id)
    assert Post.exists?(user_id: @friend.id, title: "Friend's breath")
    assert Post.exists?(user_id: @other.id, title: "Quoting", quoted_post_id: nil)
  end

  test "a super admin can delete such a member too" do
    boss = create_member("leaver_boss", role: :super_admin)
    sign_in boss

    delete admin_user_path(@leaver)

    assert_redirected_to admin_users_path
    assert_not User.exists?(@leaver.id)
  end
end
