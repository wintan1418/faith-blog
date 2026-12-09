# frozen_string_literal: true

require "test_helper"

class StatusTest < ActiveSupport::TestCase
  setup do
    @author = create_member("st_author")
    @follower = create_member("st_follower")
    @connection = create_member("st_connection")
    @close = create_member("st_close")
    @member = create_member("st_member")
    @stranger = create_member("st_stranger")
    Follow.create!(follower: @follower, following: @author)
    ConnectionRequest.insert!({ sender_id: @connection.id, receiver_id: @author.id, status: ConnectionRequest.statuses[:accepted],
                                created_at: Time.current, updated_at: Time.current })
    @author.close_friendships.create!(friend: @close)
    @community = Community.create!(name: "Status Crew", kind: "workplace", owner: @author)
    @community.community_memberships.create!(user: @author, role: :owner)
    @community.community_memberships.create!(user: @member)
  end

  def text_status(**attrs)
    @author.statuses.create!(kind: :text, body: "Good morning brethren", background: "evergreen", **attrs)
  end

  def visible?(status, viewer) = Status.visible_to(viewer).exists?(status.id)

  test "lasts 24 hours" do
    s = text_status
    assert_in_delta 24.hours.from_now, s.expires_at, 5
    assert visible?(s, @author)
    travel 25.hours do
      refute visible?(s, @author)
      refute visible?(s, @follower)
    end
  end

  test "followers audience: followers and connections, nobody else" do
    s = text_status(audience: :followers)
    assert visible?(s, @follower)
    assert visible?(s, @connection)
    refute visible?(s, @close)
    refute visible?(s, @stranger)
  end

  test "connections audience: connections only" do
    s = text_status(audience: :connections)
    assert visible?(s, @connection)
    refute visible?(s, @follower)
    refute visible?(s, @stranger)
  end

  test "close friends audience: only the list" do
    s = text_status(audience: :close_friends)
    assert visible?(s, @close)
    refute visible?(s, @follower)
    refute visible?(s, @connection)
  end

  test "community audience: only that community's members, and only one you belong to" do
    s = text_status(audience: :community, community: @community)
    assert visible?(s, @member)
    refute visible?(s, @follower)

    other = Community.create!(name: "Not Mine", kind: "group", owner: @stranger)
    bad = @author.statuses.build(kind: :text, body: "Hi", background: "mint", audience: :community, community: other)
    refute bad.valid?
    assert_includes bad.errors[:community], "must be one you belong to"
  end

  test "blocked either way never see each other's statuses" do
    s = text_status
    MessageBlock.create!(blocker: @author, blocked: @follower)
    refute visible?(s, @follower.reload)

    s2 = text_status(audience: :connections)
    MessageBlock.create!(blocker: @connection, blocked: @author)
    refute visible?(s2, @connection.reload)
  end

  test "removed, blocked-by-moderation and inactive authors are hidden from others" do
    s = text_status
    s.remove!(notify: false)
    refute visible?(s, @follower)
    refute visible?(s, @author)

    s2 = text_status
    s2.update_columns(moderation_status: Status.moderation_statuses[:pending_review])
    refute visible?(s2, @follower)
    assert visible?(s2, @author), "the author still sees their own"

    s3 = text_status
    @author.update_columns(active: false)
    refute visible?(s3, @follower)
  end

  test "text needs words; photo needs a picture; limits apply" do
    refute @author.statuses.build(kind: :text, body: " ", background: "evergreen").valid?
    assert @author.statuses.build(kind: :text, body: "x" * 700, background: "evergreen").valid?
    refute @author.statuses.build(kind: :text, body: "x" * 701, background: "evergreen").valid?
    refute @author.statuses.build(kind: :text, body: "Hi", background: "neon").valid?
    photo = @author.statuses.build(kind: :photo, body: "caption")
    refute photo.valid?
    assert_includes photo.errors[:image], "is needed for a photo status"
  end

  test "at most 30 a day" do
    Status::DAILY_LIMIT.times { |i| text_status(body: "Status #{i}") }
    extra = @author.statuses.build(kind: :text, body: "One more", background: "evergreen")
    refute extra.valid?
    assert_match(/30 statuses today/, extra.errors.full_messages.to_sentence)
  end

  test "offensive words are refused" do
    s = @author.statuses.build(kind: :text, body: "you idiot", background: "evergreen")
    refute s.valid?
  end

  test "removing tells the author" do
    s = text_status
    assert_difference -> { @author.notifications.where(notification_type: :content_removed).count }, 1 do
      s.remove!
    end
    assert_match(/status was removed/, @author.notifications.last.message_text(emoji: false))
  end
end
