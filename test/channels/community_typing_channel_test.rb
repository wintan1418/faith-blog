# frozen_string_literal: true

require "test_helper"

# "Sarah is typing…" in a community channel: members only, and a private
# channel's typing only for the people who can see that channel.
class CommunityTypingChannelTest < ActionCable::Channel::TestCase
  setup do
    @owner, @member, @outsider = %w[ty_owner ty_member ty_outsider].map { |name| create_member(name) }
    @community = Community.create!(name: "Typing Test", kind: :church, owner: @owner)
    @community.community_memberships.create!(user: @owner, role: :owner)
    @community.community_memberships.create!(user: @member)
    @leaders = @community.channels.create!(name: "Leaders", private: true)
  end

  test "a member hears and shares typing in General" do
    stub_connection current_user: @member
    subscribe community: @community.slug
    assert subscription.confirmed?
    assert_has_stream_for [ @community, "general" ]

    assert_broadcast_on(CommunityTypingChannel.broadcasting_for([ @community, "general" ]),
                        user_id: @member.id, name: @member.display_name.presence || @member.username, typing: true) do
      perform :typing, typing: true
    end
  end

  test "a private channel's typing is only for the people in it" do
    stub_connection current_user: @owner
    subscribe community: @community.slug, room: @leaders.slug
    assert subscription.confirmed?
    assert_has_stream_for [ @community, @leaders.id ]

    stub_connection current_user: @member
    subscribe community: @community.slug, room: @leaders.slug
    assert subscription.rejected?
  end

  test "someone outside the community is turned away" do
    stub_connection current_user: @outsider
    subscribe community: @community.slug
    assert subscription.rejected?
  end
end
