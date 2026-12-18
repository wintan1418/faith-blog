# frozen_string_literal: true

require "test_helper"

class ReelsAnnouncementTest < ActiveSupport::TestCase
  include ReelHelpers

  setup do
    @founder = create_member("wintan", role: :admin)
    @reel = published_reel(@founder, caption: "Partner with us to bring Reels to everyone", sample: true)
    @ada = create_member("ra_ada")
    @ben = create_member("ra_ben")
  end

  test "every member gets the reel with the note and links, once" do
    assert_equal 2, ReelsAnnouncement.deliver!
    message = Message.where(sender: @founder).order(:id).last
    assert_equal @reel, message.reel
    assert_includes message.body, ReelsAnnouncement::DONATE_URL
    assert_includes message.body, ReelsAnnouncement::FUTURE_URL
    assert_includes message.body, ReelsAnnouncement::REELS_URL

    assert_equal 0, ReelsAnnouncement.deliver!, "running it again sends nothing"
  end

  test "the founder doesn't message themselves" do
    ReelsAnnouncement.deliver!
    assert_not Conversation.between(@founder, @founder)&.messages&.exists?
  end

  test "a new member gets it right after their welcome note" do
    newcomer = create_member("ra_new")
    WelcomeNote.deliver(newcomer)
    messages = Conversation.between(@founder, newcomer).messages.order(:id)
    assert_equal 2, messages.size
    assert_equal @reel, messages.last.reel
  end

  test "members welcomed later (who joined before) don't get it from the welcome" do
    oldie = create_member("ra_old")
    WelcomeNote.deliver(oldie, existing: true)
    assert_not Conversation.between(@founder, oldie).messages.where(reel: @reel).exists?
  end
end
