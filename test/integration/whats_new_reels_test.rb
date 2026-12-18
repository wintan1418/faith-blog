# frozen_string_literal: true

require "test_helper"

class WhatsNewReelsTest < ActionDispatch::IntegrationTest
  include ReelHelpers

  setup do
    @founder = create_member("wintan", role: :admin)
    published_reel(@founder, caption: "Partner with us to bring Reels to everyone", sample: true)
    @member = create_member("wnr_member")
    @member.update_columns(created_at: 1.week.ago)
    Announcement.create!(kind: :release, kicker: "Coming to Brethreign", title: "Reels trailer", user: @founder, body: <<~BODY)
      🎬 You've seen the reels - Real, right? [[reel_preview]]
      💚 Let's make it happen - Partner with us. [[partner]]
    BODY
  end

  test "the trailer slides play a reel and link to partner and the future page" do
    sign_in @member
    get feed_path
    assert_select "dialog.wn video.wn-reel[src]"
    assert_select "dialog.wn a[data-testid=wn-reels][href=?]", reels_path
    assert_select "dialog.wn a[data-testid=wn-partner][href=?]", donation_path
    assert_select "dialog.wn a[href=?]", future_path
  end
end
