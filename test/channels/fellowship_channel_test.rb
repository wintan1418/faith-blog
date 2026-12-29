# frozen_string_literal: true

require "test_helper"

class FellowshipChannelTest < ActionCable::Channel::TestCase
  setup do
    @host, @guest, @outsider = %w[flc_host flc_guest flc_out].map { |name| create_member(name) }
    @game = FellowshipGame.create!(host: @host, invitee: @guest, theme: "rest")
  end

  test "each player hears the game on their own stream" do
    [ @host, @guest ].each do |member|
      stub_connection current_user: member
      subscribe game_id: @game.id
      assert subscription.confirmed?
      assert_has_stream_for [ @game, member ]
    end
  end

  test "anyone else is turned away" do
    stub_connection current_user: @outsider
    subscribe game_id: @game.id
    assert subscription.rejected?
  end

  test "typing reaches the other player only" do
    @game.join!(@guest)
    stub_connection current_user: @host
    subscribe game_id: @game.id
    assert_broadcast_on(FellowshipChannel.broadcasting_for([ @game, @guest ]), { type: "typing", user_id: @host.id }) do
      perform :typing
    end
  end
end
