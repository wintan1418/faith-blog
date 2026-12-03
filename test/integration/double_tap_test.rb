# frozen_string_literal: true

require "test_helper"

# A double tap on Like / Follow / Bookmark / Reshare / Join sends two requests
# at once. Both see "not there yet", both insert, and the second insert trips
# the unique index (ActiveRecord::RecordNotUnique). That must be a success,
# not a 500.
class DoubleTapTest < ActionDispatch::IntegrationTest
  # Simulates the race: the armed model's next new-record save finds that
  # the other tap's row landed first, and the database rejects ours.
  module Racer
    ARMED = Set.new

    def save(**options)
      return super unless new_record? && ARMED.delete?(self.class)

      self.class.new(attributes.except("id", "created_at", "updated_at")).save!(validate: false) # the other tap
      raise ActiveRecord::RecordNotUnique, "duplicate key value violates unique constraint (double tap)"
    end
  end

  [ Like, Bookmark, Reshare, Follow, RoomMembership ].each { |model| model.prepend(Racer) }

  def race(model)
    Racer::ARMED << model
    yield
  ensure
    Racer::ARMED.clear
  end

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @me = create_member("tapper")
    @author = create_member("tap_author")
    @post = Post.create!(user: @author, title: "Morning", content: "Grace for today", status: :published,
                         moderation_status: :approved, published_at: 1.hour.ago)
    sign_in @me
  end

  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "like" do
    race(Like) { post likes_path(likeable_type: "Post", likeable_id: @post.id), as: :turbo_stream }
    assert_response :success
    assert_equal 1, Like.where(user: @me, likeable: @post).count

    post likes_path(likeable_type: "Post", likeable_id: @post.id), as: :turbo_stream # a plain second tap
    assert_response :success
    assert_equal 1, Like.where(user: @me, likeable: @post).count
  end

  test "bookmark" do
    race(Bookmark) { post post_bookmark_path(@post), as: :turbo_stream }
    assert_response :success
    assert_equal 1, @me.bookmarks.where(post: @post).count
  end

  test "reshare" do
    race(Reshare) { post post_reshare_path(@post), as: :turbo_stream }
    assert_response :success
    assert_equal 1, @me.reshares.where(post: @post).count
  end

  test "follow, raced and repeated" do
    race(Follow) { post follow_user_path(@author.username), as: :turbo_stream }
    assert_response :success
    assert_equal 1, @me.active_follows.where(following: @author).count

    post follow_user_path(@author.username)
    assert_redirected_to user_path(@author.username)
    assert_match(/now following/, flash[:notice])
  end

  test "joining a room, raced and repeated" do
    room = Room.create!(name: "Tap Room", description: "x", is_public: true)
    race(RoomMembership) { post join_room_path(room) }
    assert_redirected_to room_path(room)
    assert_match(/joined/, flash[:notice])

    post join_room_path(room)
    assert_match(/joined/, flash[:notice])
    assert_equal 1, @me.room_memberships.where(room: room).count
  end

  test "joining a prayer chain twice notifies once" do
    @post.update_columns(prayer_status: Post.prayer_statuses[:prayer_pending])
    2.times do
      post join_prayer_chain_post_path(@post)
      assert_response :redirect
    end
    assert_equal 1, @me.prayer_intercessions.where(post: @post).count
    assert_equal 1, @author.notifications.where(notification_type: :prayer_joined).count
  end

  test "find_or_create_once_by! returns the winner's row when the insert loses the race" do
    winner = @me.message_blocks.create!(blocked: @author)
    lookups = 0
    real_find_by = MessageBlock.method(:find_by)
    missing_first = ->(*args) { (lookups += 1) == 1 ? nil : real_find_by.call(*args) }

    MessageBlock.stub(:find_by, missing_first) do # uniqueness check catches it (RecordInvalid)
      assert_equal winner, @me.message_blocks.find_or_create_once_by!(blocked: @author)
    end

    lookups = 0
    MessageBlock.stub(:find_by, missing_first) do # the index catches it (RecordNotUnique)
      MessageBlock.stub(:create!, ->(*) { raise ActiveRecord::RecordNotUnique, "dup" }) do
        assert_equal winner, @me.message_blocks.find_or_create_once_by!(blocked: @author)
      end
    end
  end

  test "find_or_create_once_by! still raises a real validation error" do
    assert_raises(ActiveRecord::RecordInvalid) { @me.message_blocks.find_or_create_once_by!(blocked: nil) }
  end
end
