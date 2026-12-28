# frozen_string_literal: true

require "test_helper"

# Nobody can block the super admin: no button, the request is refused, and
# an old block never hides anything from them.
class SuperAdminBlockTest < ActionDispatch::IntegrationTest
  setup do
    @boss = create_member("block_boss", role: :super_admin)
    @member = create_member("block_member")
  end

  test "a member can't block the super admin" do
    sign_in @member
    get user_path(@boss.username)
    assert_select "form[action^='#{message_blocks_path}']", 0

    assert_no_difference -> { MessageBlock.count } do
      post message_blocks_path(user_id: @boss.id)
    end
    assert_match(/can't be blocked/, flash[:alert])
    assert_not MessageBlock.new(blocker: @member, blocked: @boss).valid?
  end

  test "an old block on the super admin hides nothing from them" do
    MessageBlock.new(blocker: @member, blocked: @boss).save!(validate: false)
    assert_empty @boss.reload.blocked_user_ids
    assert_includes @member.reload.blocked_user_ids, @boss.id
  end

  test "the super admin can still block someone, and members still block each other" do
    MessageBlock.create!(blocker: @boss, blocked: @member)
    assert_includes @boss.reload.blocked_user_ids, @member.id

    other = create_member("block_other")
    sign_in @member
    post message_blocks_path(user_id: other.id)
    assert MessageBlock.between?(@member, other)
  end
end
