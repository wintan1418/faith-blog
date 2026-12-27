# frozen_string_literal: true

require "test_helper"

class QuizDuelChannelTest < ActionCable::Channel::TestCase
  setup do
    @host, @guest, @outsider = %w[qdc_host qdc_guest qdc_out].map { |name| create_member(name) }
    @duel = QuizDuel.create!(host: @host, invitee: @guest)
  end

  test "the host and the invitee hear the match" do
    [ @host, @guest ].each do |member|
      stub_connection current_user: member
      subscribe duel_id: @duel.id
      assert subscription.confirmed?
      assert_has_stream_for @duel
    end
  end

  test "anyone else is turned away" do
    stub_connection current_user: @outsider
    subscribe duel_id: @duel.id
    assert subscription.rejected?
  end
end
