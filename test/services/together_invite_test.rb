# frozen_string_literal: true

require "test_helper"

class TogetherInviteTest < ActiveSupport::TestCase
  include ReelHelpers

  setup do
    @founder = create_member("wintan", role: :admin)
    # The Reels message new members also get carries its own sample reel.
    published_reel(@founder, caption: "Partner with us to bring Reels to everyone", sample: true)
    @reel = published_reel(@founder, caption: "21 Days Together starts 1 January. Join us")
    @ada = create_member("ti_ada")
  end

  test "every member gets the video with the plan and app links, once" do
    assert_equal 1, TogetherInvite.deliver!
    message = Conversation.between(@founder, @ada).messages.last
    assert_equal @reel, message.reel
    assert_includes message.body, TogetherInvite::PLAN
    assert_includes message.body, TogetherInvite::IOS
    assert_includes message.body, TogetherInvite::ANDROID
    assert_equal 0, TogetherInvite.deliver!, "running it again sends nothing"
  end

  test "a new member gets it after their welcome note while the 21 days are on" do
    travel_to Date.new(2027, 1, 5).in_time_zone("Africa/Lagos").change(hour: 12) do
      newcomer = create_member("ti_new")
      WelcomeNote.deliver(newcomer)
      message = Conversation.between(@founder, newcomer).messages.where(reel: @reel).last
      assert message, "the Together video came with the welcome"
      assert_includes message.body, "It's on now"
    end
  end

  test "after 21 January new members don't get it" do
    travel_to Date.new(2027, 1, 22).in_time_zone("Africa/Lagos").change(hour: 12) do
      newcomer = create_member("ti_late")
      WelcomeNote.deliver(newcomer)
      assert_not Conversation.between(@founder, newcomer)&.messages&.where(reel: @reel)&.exists?
    end
  end
end
