# frozen_string_literal: true

require "test_helper"

# "Can we see your face?": members without a profile photo see a gentle nudge
# on the feed, once a month at most, never on top of "What's new".
class PhotoNudgeTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = create_member("faceless_friend", welcomed_at: Time.current, tour_completed_at: Time.current)
    @me.update_columns(created_at: 3.days.ago, seen_release_id: Announcement.maximum(:id).to_i)
    # One pop-up at a time: "Follow us" comes first for members who joined before it.
    @me.dismiss_card!(CelebrationsHelper::FOLLOW_SOCIALS_KEY)
  end

  test "a member without a photo sees it on the feed" do
    sign_in @me
    get feed_path
    assert_select "dialog[data-testid=photo-nudge]", text: /can we see your face/
    assert_select "dialog[data-testid=photo-nudge] a[href=?]", edit_settings_profile_path
  end

  test "not once it was shown this month, and back next month if there's still no photo" do
    sign_in @me
    travel_to Time.zone.local(2026, 12, 5, 12) do
      @me.dismiss_card!("photo-nudge-2026-12")
      get feed_path
      assert_select "dialog[data-testid=photo-nudge]", count: 0
    end
    travel_to Time.zone.local(2027, 1, 5, 12) do
      get feed_path
      assert_select "dialog[data-testid=photo-nudge]"
    end
  end

  test "not for members with a photo, brand-new members, or on top of What's new" do
    png = Vips::Image.black(8, 8, bands: 3).pngsave_buffer
    with_photo = create_member("with_photo", welcomed_at: Time.current, tour_completed_at: Time.current)
    with_photo.update_columns(created_at: 3.days.ago, seen_release_id: Announcement.maximum(:id).to_i)
    with_photo.profile.avatar.attach(io: StringIO.new(png), filename: "me.png", content_type: "image/png")
    sign_in with_photo
    get feed_path
    assert_select "dialog[data-testid=photo-nudge]", count: 0

    newbie = create_member("brand_new", welcomed_at: Time.current, tour_completed_at: Time.current)
    sign_in newbie
    get feed_path
    assert_select "dialog[data-testid=photo-nudge]", count: 0

    Announcement.create!(kind: :release, kicker: "What's new", title: "What's new · test", body: "✨ Thing — A new thing.")
    sign_in @me
    get feed_path
    assert_select "dialog[data-testid=photo-nudge]", count: 0
  end

  test "staff can preview it even with a photo, and previewing isn't counted" do
    admin = create_member("nudge_admin", welcomed_at: Time.current, tour_completed_at: Time.current)
    admin.update_columns(role: User.roles[:admin], seen_release_id: Announcement.maximum(:id).to_i)
    admin.profile.avatar.attach(io: StringIO.new(Vips::Image.black(8, 8, bands: 3).pngsave_buffer), filename: "a.png", content_type: "image/png")
    sign_in admin
    get feed_path(preview: "photo-nudge")
    assert_select "dialog[data-testid=photo-nudge][data-photo-nudge-key-value='']"
    get feed_path
    assert_select "dialog[data-testid=photo-nudge]", count: 0

    admin.update_columns(role: User.roles[:super_admin])
    get feed_path(preview: "photo-nudge")
    assert_select "dialog[data-testid=photo-nudge][data-photo-nudge-key-value='']", 1, "super admins can preview too"

    sign_in @me
    get feed_path(preview: "photo-nudge")
    assert_select "dialog[data-testid=photo-nudge][data-photo-nudge-key-value^='photo-nudge-']", 1, "members just get the normal one"
  end
end
