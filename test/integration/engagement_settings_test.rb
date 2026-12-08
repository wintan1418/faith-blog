# frozen_string_literal: true

require "test_helper"

# Members can turn off "We missed you" notes and Friday Night Live alerts;
# only admins open Friday Night Live in the admin.
class EngagementSettingsTest < ActionDispatch::IntegrationTest
  test "notification settings switch both off and on again" do
    user = create_member("settings_sol")
    sign_in user
    get edit_settings_notifications_path
    assert_select "input[name=we_missed_you][type=checkbox][checked]"
    assert_select "input[name=friday_night_live][type=checkbox][checked]"

    patch settings_notifications_path, params: { email_notifications_enabled: "1", we_missed_you: "0", friday_night_live: "0" }
    user.reload
    assert user.card_dismissed?(WinBack::OPT_OUT_KEY)
    assert user.card_dismissed?(FridayNightLive::OPT_OUT_KEY)

    patch settings_notifications_path, params: { email_notifications_enabled: "1", we_missed_you: "1", friday_night_live: "1" }
    user.reload
    assert_not user.card_dismissed?(WinBack::OPT_OUT_KEY)
    assert_not user.card_dismissed?(FridayNightLive::OPT_OUT_KEY)
  end

  test "Friday Night Live admin is for admins only, and a finished Friday can't change" do
    sign_in create_member("plain_pat")
    get admin_friday_nights_path
    assert_response :redirect

    sign_out :user
    admin = create_member("fnl_admin", role: :admin)
    sign_in admin
    get admin_friday_nights_path
    assert_response :success
    past = FridayNight.create!(night_on: Date.new(2026, 12, 4), activity: "quiz")
    patch admin_friday_night_path(past), params: { friday_night: { skipped: "1" } }
    assert_redirected_to admin_friday_nights_path
    assert_not past.reload.skipped?
  end
end
