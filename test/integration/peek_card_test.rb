# frozen_string_literal: true

require "test_helper"

# The pop-up profile card over names and photos (users#peek).
class PeekCardTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("peek_me")
    @them = create_member("peek_them")
    @them.profile.update!(bio: "Nurse in Leeds. Learning to pray before I plan.")
    @friend = create_member("peek_friend")
    [ [ @me, @friend ], [ @them, @friend ] ].each do |a, b|
      ConnectionRequest.new(sender: a, receiver: b, status: :accepted).save!(validate: false)
    end
    sign_in @me
  end

  test "the card shows who they are, their numbers, people you both know and Follow" do
    get peek_user_path(@them.username)
    assert_response :success
    assert_no_match(/<html/i, response.body)
    assert_select "[data-testid=peek-card] .pk-handle", "@peek_them"
    assert_select ".pk-bio", /Learning to pray/
    assert_select ".pk-stats a[href='#{followers_user_path(@them.username)}']"
    assert_select "[data-testid=peek-mutuals]", /peek_friend/
    assert_select "[data-follow-actions='#{@them.id}']"
  end

  test "your own card offers Edit profile" do
    get peek_user_path(@me.username)
    assert_select ".pk-actions a[href='#{edit_settings_profile_path}']"
    assert_select "[data-testid=peek-mutuals]", 0
  end

  test "private and blocked profiles give no card" do
    @them.profile.update!(public_profile: false)
    get peek_user_path(@them.username)
    assert_response :no_content

    @friend.profile.update!(public_profile: true)
    MessageBlock.create!(blocker: @friend, blocked: @me)
    get peek_user_path(@friend.username)
    assert_response :no_content
  end

  test "the card is on the page for signed-in members, not for visitors" do
    get feed_path
    assert_select "#peek-card[data-controller=peek]"
    sign_out @me
    get root_path
    assert_select "#peek-card", 0
  end
end
