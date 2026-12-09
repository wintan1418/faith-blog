# frozen_string_literal: true

require "test_helper"

class StatusShareTest < ActiveSupport::TestCase
  setup do
    @sharer = create_member("ss_sharer")
    @writer = create_member("ss_writer")
    @public_room = Room.create!(name: "Open Room", description: "x", is_public: true)
    @private_room = Room.create!(name: "Inner Room", description: "x", is_public: false)
  end

  def breath(room: @public_room, **attrs)
    Post.create!(user: @writer, room: room, content: "Grace for today", status: :published, moderation_status: :approved,
                 published_at: 1.minute.ago, **attrs)
  end

  test "shares a public breath as a status with a caption and audience" do
    post = breath
    status = StatusShare.create!(user: @sharer, shareable: post, caption: "This blessed me", audience: :connections)
    assert status.kind_shared?
    assert_equal [ post, "This blessed me", "connections" ], [ status.shareable, status.body, status.audience ]
    assert_nil status.background
  end

  test "private-room, held, draft and unseen breaths can't be shared" do
    @private_room.room_memberships.create!(user: @sharer)
    assert_raises(StatusShare::NotShareable) { StatusShare.create!(user: @sharer, shareable: breath(room: @private_room)) }
    assert_match(/private room/, StatusShare.refusal(@sharer, breath(room: @private_room)))

    held = breath
    held.update_columns(moderation_status: Post.moderation_statuses[:pending_review])
    refute StatusShare.shareable?(@sharer, held)
    refute StatusShare.shareable?(@sharer, breath(status: :draft, published_at: nil))
  end

  test "a shared status goes when its breath is deleted" do
    post = breath
    status = StatusShare.create!(user: @sharer, shareable: post)
    post.destroy
    refute Status.exists?(status.id)
  end

  test "shared statuses need something to share, and captions are limited" do
    refute @sharer.statuses.build(kind: :shared).valid?
    refute @sharer.statuses.build(kind: :shared, shareable: breath, body: "x" * 701).valid?
  end

  test "only known types can be looked up" do
    assert_raises(ActiveRecord::RecordNotFound) { StatusShare.find_shareable("User", @writer.id) }
  end
end
