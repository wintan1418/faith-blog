# frozen_string_literal: true

require "test_helper"

# Local time end to end: the device report, the privacy settings and where
# the time shows (chat header, profile, inbox, people rows).
class LocalTimeFlowTest < ActionDispatch::IntegrationTest
  setup do
    @ada = create_member("ltf_ada", time_zone: "Africa/Lagos")
    @ben = create_member("ltf_ben", time_zone: "America/Chicago")
    @conversation = Conversation.find_or_create_between!(@ada, @ben)
    @conversation.messages.create!(sender: @ada, body: "Hi Ben")
  end

  test "the device report needs a sign-in" do
    patch my_time_zone_path, params: { time_zone: "Europe/London" }, as: :json
    assert_response :unauthorized
  end

  test "the device report saves a real zone" do
    sign_in @ben
    patch my_time_zone_path, params: { time_zone: "Europe/London" }, as: :json
    assert_response :no_content
    assert_equal "Europe/London", @ben.reload.time_zone

    patch my_time_zone_path, params: { time_zone: "Nowhere/Land" }, as: :json
    assert_response :unprocessable_entity
    assert_equal "Europe/London", @ben.reload.time_zone
  end

  test "pages carry the capture controller with the saved zone" do
    sign_in @ben
    get feed_path
    assert_select "[data-controller='time-zone-capture'][data-time-zone-capture-current-value='America/Chicago']"

    @ben.update_columns(time_zone_auto: false)
    get feed_path
    assert_select "[data-controller='time-zone-capture']", count: 0
  end

  test "the chat header shows Ada's time to Ben, whom she messaged" do
    travel_to Time.utc(2026, 12, 24, 21, 42) do # 10:42 pm in Lagos
      sign_in @ben
      get conversation_path(@conversation)
      assert_select ".msg-thread-head .ltime--chat.is-night[data-local-clock-zone-value='Africa/Lagos']", text: /10:42 pm\s+for ltf_ada/
    end
  end

  test "Ada doesn't see Ben's time when he keeps it to people he knows" do
    @ben.update_columns(local_time_visibility: User.local_time_visibilities[:people_i_know])
    sign_in @ada
    get conversation_path(@conversation)
    assert_response :success
    assert_select ".ltime", count: 0
  end

  test "the inbox shows a moon on threads where it's night for them" do
    travel_to Time.utc(2026, 12, 24, 23, 0) do # midnight in Lagos
      sign_in @ben
      get conversations_path
      assert_select ".msg-row .ltime--inbox.is-night"
    end
  end

  test "the profile says how far ahead they are" do
    travel_to Time.utc(2026, 12, 24, 15, 15) do # 4:15 pm Lagos, 9:15 am Chicago
      sign_in @ben
      get user_path(@ada.username, tab: "about") # local time is on About
      assert_select ".ltime--profile", text: /4:15 pm local time, 7 hours ahead of you/
    end
  end

  test "signed-in strangers see it by default; guests never do" do
    stranger = create_member("ltf_stranger")
    sign_in stranger
    get user_path(@ada.username, tab: "about")
    assert_select ".ltime--profile", count: 1

    @ada.update_columns(local_time_visibility: User.local_time_visibilities[:people_i_know])
    get user_path(@ada.username, tab: "about")
    assert_select ".ltime", count: 0

    sign_out stranger
    @ada.update_columns(local_time_visibility: User.local_time_visibilities[:everyone])
    get user_path(@ada.username)
    assert_select ".ltime", count: 0
  end

  test "privacy settings change who sees it and fix a zone by hand" do
    sign_in @ada
    get edit_settings_privacy_path
    assert_select "#local-time input[name='user[local_time_visibility]'][value='everyone'][checked]"

    patch settings_privacy_path, params: { user: { local_time_visibility: "nobody", time_zone_auto: "0", time_zone: "Europe/Paris" } }
    assert_redirected_to edit_settings_privacy_path
    @ada.reload
    assert @ada.local_time_for_nobody?
    assert_not @ada.time_zone_auto?
    assert_equal "Europe/Paris", @ada.time_zone

    patch settings_privacy_path, params: { user: { local_time_visibility: "sideways", time_zone_auto: "1", time_zone: "Asia/Tokyo" } }
    @ada.reload
    assert @ada.local_time_for_nobody?, "an unknown choice is ignored"
    assert @ada.time_zone_auto?
    assert_equal "Europe/Paris", @ada.time_zone, "automatic mode leaves the zone to the device"
  end
end
