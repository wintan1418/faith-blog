# frozen_string_literal: true

require "test_helper"

# Send later through the app: the night note, scheduling from the composer,
# the Scheduled list at the top of the inbox, edit, send now and cancel.
class ScheduledMessagesFlowTest < ActionDispatch::IntegrationTest
  setup do
    @ada = create_member("smf_ada", time_zone: "Africa/Lagos")
    @ben = create_member("smf_ben", time_zone: "America/Chicago")
    @chat = Conversation.find_or_create_between!(@ada, @ben)
    @chat.messages.create!(sender: @ben, body: "Hi Ada") # Ben messaged Ada, so Ada may see his time
  end

  test "the composer offers to send at 8 am their time when it's night for them" do
    travel_to Time.utc(2026, 12, 25, 5, 48) do # 11:48 pm in Chicago
      sign_in @ada
      get conversation_path(@chat)
      assert_select ".sl-nudge", text: /It's\s+11:48 pm\s+for smf_ben/
      assert_select ".sl-nudge button[name='send_at_preset'][value='morning']", text: /Send at 8:00 am smf_ben's time/
      assert_select ".msg-attach-menu", text: /Send later/
    end
  end

  test "no night note in their daytime, or when you can't see their time" do
    travel_to Time.utc(2026, 12, 25, 18, 0) do # noon in Chicago
      sign_in @ada
      get conversation_path(@chat)
      assert_select ".sl-nudge", count: 0
    end

    # Night in Lagos too, but Ada keeps her time to people she knows and never messaged Ben.
    @ada.update_columns(local_time_visibility: User.local_time_visibilities[:people_i_know])
    travel_to Time.utc(2026, 12, 25, 5, 48) do
      sign_in @ben
      get conversation_path(@chat)
      assert_select ".sl-nudge", count: 0
    end
  end

  test "schedule for their morning, see it waiting, then it's in the inbox list" do
    travel_to Time.utc(2026, 12, 25, 5, 48) do
      sign_in @ada
      post conversation_scheduled_messages_path(@chat), params: { message: { body: "Merry Christmas Ben!" }, send_at_preset: "morning" },
                                                        as: :turbo_stream
      assert_response :success
      scheduled = ScheduledMessage.last
      assert_equal Time.utc(2026, 12, 25, 14, 0), scheduled.send_at # 8 am Chicago
      assert_match "Merry Christmas Ben!", response.body
      assert_match "Sends Tomorrow 8:00 am smf_ben&#39;s time (3:00 pm yours)", response.body # still the 24th in Chicago

      get conversations_path
      assert_select "#scheduled_inbox .sl-inbox-row", count: 1
      assert_select "#scheduled_inbox .sl-inbox-when", text: "Tomorrow 8:00 am smf_ben's time (3:00 pm yours)"
    end
  end

  test "schedule at a picked time" do
    sign_in @ada
    at = 3.days.from_now.change(sec: 0)
    post conversation_scheduled_messages_path(@chat), params: { message: { body: "Later" }, send_at: at.iso8601 }
    assert_redirected_to conversation_path(@chat)
    assert_equal at, ScheduledMessage.last.send_at
  end

  test "photos and files can't be scheduled yet" do
    sign_in @ada
    image = fixture_file_upload("celebration_art.png", "image/png")
    post conversation_scheduled_messages_path(@chat), params: { message: { body: "Look", images: [ image ] }, send_at_preset: "morning" },
                                                      as: :turbo_stream
    assert_response :unprocessable_entity
    assert_equal 0, ScheduledMessage.count
  end

  test "edit, send now and cancel, only your own" do
    sign_in @ada
    scheduled = @chat.scheduled_messages.create!(sender: @ada, body: "First", send_at: 2.days.from_now)
    new_time = 3.days.from_now.change(sec: 0)

    patch scheduled_message_path(scheduled), params: { scheduled_message: { body: "Edited", send_at: new_time.iso8601 } }, as: :turbo_stream
    assert_response :success
    scheduled.reload
    assert_equal "Edited", scheduled.body
    assert_equal new_time, scheduled.send_at

    assert_difference -> { @chat.messages.count }, 1 do
      post send_now_scheduled_message_path(scheduled), as: :turbo_stream
    end
    assert scheduled.reload.sent?

    other = @chat.scheduled_messages.create!(sender: @ada, body: "Second", send_at: 2.days.from_now)
    delete scheduled_message_path(other), as: :turbo_stream
    assert other.reload.cancelled?

    sign_in @ben
    third = @chat.scheduled_messages.create!(sender: @ada, body: "Third", send_at: 2.days.from_now)
    delete scheduled_message_path(third)
    assert_response :not_found
    assert third.reload.pending?
  end

  test "can't schedule into someone else's chat" do
    outsider = create_member("smf_out")
    sign_in outsider
    post conversation_scheduled_messages_path(@chat), params: { message: { body: "Hi" }, send_at_preset: "morning" }
    assert_response :not_found
  end
end
