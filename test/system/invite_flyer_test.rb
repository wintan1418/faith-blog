# frozen_string_literal: true

require "application_system_test_case"

# "Share the news": a member makes a personal invite flyer (their name and a
# QR code that joins through them), from the Invite page or the one-time
# pop-up on the feed.
class InviteFlyerTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    @me = create_member("flyer_maker", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    # Already past the one-time "Follow us" pop-up, which comes before this one.
    @me.update_columns(created_at: 3.days.ago, seen_release_id: Announcement.maximum(:id).to_i,
                       dismissed_cards: [ CelebrationsHelper::FOLLOW_SOCIALS_KEY ])
    @me.profile.avatar.attach(io: StringIO.new(Vips::Image.black(8, 8, bands: 3).pngsave_buffer), filename: "a.png", content_type: "image/png")
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  def canvas_size
    page.evaluate_script("(() => { const c = document.querySelector('dialog.adv-card-sheet canvas'); return c.width + 'x' + c.height })()")
  end

  test "the Invite page makes my personal flyer, story and square" do
    visit invite_friends_path
    find("[data-testid=make-my-flyer]").click
    assert_selector "dialog.adv-card-sheet canvas[data-testid=invite-flyer-canvas]", wait: 10
    assert_equal "1080x1920", canvas_size
    if ENV["SAVE_CARD"]
      data = page.evaluate_script("document.querySelector('dialog.adv-card-sheet canvas').toDataURL('image/png')")
      File.binwrite(Rails.root.join("tmp/invite-flyer-story.png"), Base64.decode64(data.split(",", 2).last))
    end
    find("dialog.adv-card-sheet [data-format=square]").click
    assert_equal "1080x1080", canvas_size
    if ENV["SAVE_CARD"]
      data = page.evaluate_script("document.querySelector('dialog.adv-card-sheet canvas').toDataURL('image/png')")
      File.binwrite(Rails.root.join("tmp/invite-flyer-square.png"), Base64.decode64(data.split(",", 2).last))
    end
  end

  test "the feed offers it once in a pop-up" do
    visit feed_path
    assert_selector "dialog[data-testid=share-news][open]", wait: 10
    find("[data-testid=share-news-open]").click
    assert_selector "dialog.adv-card-sheet canvas[data-testid=invite-flyer-canvas]", wait: 10
    assert @me.reload.card_dismissed?("share-news-android")
  end
end
