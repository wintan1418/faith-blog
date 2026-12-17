# frozen_string_literal: true

require "test_helper"

# The inbox's signature touches: the time-of-day light (set in the browser),
# the folded privacy promise, and "Start with peace" for a new chat.
class InboxSignatureTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("sig_me", welcomed_at: Time.current, tour_completed_at: Time.current)
    @friend = create_member("sig_friend")
    @conversation = Conversation.find_or_create_between!(@me, @friend)
    sign_in @me
  end

  test "an empty chat offers opening lines that go into the message box" do
    get conversation_path(@conversation)
    assert_response :success
    assert_select ".msg-page[data-controller~=inbox-signature]"
    assert_select ".ib-starters .ib-starter", 4
    assert_select ".ib-starter[data-inbox-signature-text-param^='Peace be with you, sig_friend']"
  end

  test "once a chat has messages the opening lines step aside" do
    @conversation.messages.create!(sender: @friend, body: "Hello there")
    get conversation_path(@conversation)
    assert_select ".ib-starters", 0
  end

  test "the inbox greets you and folds the privacy promise into one line" do
    get conversations_path
    assert_select ".ib-greet[data-inbox-signature-target=greeting]"
    assert_select "details.ib-privacy summary", text: /Private by design/
    assert_select ".ib-privacy-text", text: /aren't read by anyone/
  end

  test "each chat is lit by the other person's colour, even if they never picked one" do
    @friend.update_column(:accent_color, "violet")
    get conversation_path(@conversation)
    assert_select ".msg-thread[style*='--ib-c: #{AccentPalette.for("violet")[:accent_2]}']"
    assert_select "textarea.msg-compose-input[placeholder='Write to sig_friend…']"

    @friend.update_column(:accent_color, AccentPalette::DEFAULT)
    get conversation_path(@conversation)
    assert_select ".msg-thread[style*='--ib-c: #']", 1, "a steady colour from the palette by username"
  end
end
