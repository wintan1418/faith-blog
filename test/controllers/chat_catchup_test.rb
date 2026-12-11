# frozen_string_literal: true

require "test_helper"

# An open chat asks for anything newer than its last message, so a message the
# live stream dropped still shows without leaving the chat.
class ChatCatchupTest < ActionDispatch::IntegrationTest
  setup do
    pw = "Pw-#{SecureRandom.hex(8)}"
    @me = User.create!(username: "cc_me", email: "cc_me@example.com", password: pw)
    @friend = User.create!(username: "cc_friend", email: "cc_friend@example.com", password: pw)
    @stranger = User.create!(username: "cc_stranger", email: "cc_stranger@example.com", password: pw)
    @chat = Conversation.find_or_create_between!(@me, @friend)
    @first = @chat.messages.create!(sender: @friend, body: "First hello")
    @second = @chat.messages.create!(sender: @friend, body: "Second hello")
  end

  test "the open chat carries the catch-up address" do
    sign_in @me
    get conversation_path(@chat)
    assert_select "#messages[data-controller~='chat-catchup'][data-chat-catchup-url-value=?]", newer_conversation_path(@chat)
  end

  test "newer returns only what came after the last message on screen" do
    sign_in @me
    get newer_conversation_path(@chat, after: @first.id), as: :turbo_stream
    assert_response :success
    assert_match "Second hello", response.body
    assert_no_match "First hello", response.body
    assert_select "turbo-stream[action=append][target=messages]", 1

    get newer_conversation_path(@chat, after: @second.id), as: :turbo_stream
    assert_response :success
    assert_select "turbo-stream", 0
  end

  test "someone outside the chat cannot read it this way" do
    sign_in @stranger
    get newer_conversation_path(@chat, after: @first.id), as: :turbo_stream
    assert_response :not_found
    assert_select "turbo-stream", 0
  end
end
