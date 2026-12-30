# frozen_string_literal: true

require "test_helper"

# The inbox search box narrows the list as the member types
# (conversations#filter and ?q= on the inbox): names, and from two letters on
# the words of messages they can still read, only ever in their own chats.
class InboxLiveSearchTest < ActionDispatch::IntegrationTest
  STREAM = { "Accept" => "text/vnd.turbo-stream.html" }.freeze

  setup do
    @me = create_member("search_me", welcomed_at: Time.current, tour_completed_at: Time.current)
    @grace = create_member("grace_sings")
    @peter = create_member("peter_fisher")
    @martha = create_member("martha_hosts")
    chat_with(@grace, "See you at the prayer meeting")
    chat_with(@peter, "The boat is ready for Saturday")
    chat_with(@martha, "Dinner at mine after service")
    sign_in @me
  end

  def chat_with(friend, body, from: friend)
    chat = Conversation.find_or_create_between!(@me, friend)
    chat.messages.create!(sender: from, body: body)
    chat
  end

  def filter(q, **params)
    get inbox_filter_path(q: q, **params), headers: STREAM
    assert_response :success
    assert_equal "text/vnd.turbo-stream.html", response.media_type
  end

  def names
    css_select(".msg-row-name").map { |n| n.text.strip }
  end

  test "a name narrows the list to that chat" do
    filter "pet"
    assert_select "turbo-stream[action='update'][target='msg_rows']"
    assert_equal [ "peter_fisher" ], names
    assert_select ".msg-row-name mark.msg-mark", text: "pet"
  end

  test "message words find the chat and show the matching message" do
    chat = Conversation.find_or_create_between!(@me, @grace)
    chat.messages.create!(sender: @me, body: "Thanks for tonight", created_at: 1.minute.from_now)
    filter "prayer"
    assert_equal [ "grace_sings" ], names
    assert_select ".msg-row-preview", text: /prayer meeting/
    assert_select ".msg-row-preview mark.msg-mark", text: "prayer"
    assert_select "#msg_rows_more a[href=?]", inbox_search_path(q: "prayer")
  end

  test "rows link on with the search so the list beside the chat stays narrowed" do
    filter "peter"
    chat = Conversation.find_or_create_between!(@me, @peter)
    assert_select "a.msg-row[href=?]", conversation_path(chat, q: "peter")

    get conversation_path(chat, q: "peter")
    assert_response :success
    assert_equal [ "peter_fisher" ], names
    assert_select "input[name='q'][value='peter']"
  end

  test "one letter matches the start of a name only" do
    filter "m"
    assert_equal [ "martha_hosts" ], names # "m" is in other messages too
  end

  test "nothing matching shows an empty state" do
    filter "zebra"
    assert_select "[data-testid='inbox-search-empty']", text: /No chats match "zebra"/
    assert_empty names
  end

  test "an empty search brings back the whole list" do
    filter ""
    assert_equal 3, names.size
  end

  test "someone else's chat never shows" do
    stranger = create_member("stranger_a")
    other = create_member("stranger_b")
    Conversation.find_or_create_between!(stranger, other).messages.create!(sender: stranger, body: "prayer secrets")
    filter "prayer"
    assert_equal [ "grace_sings" ], names
    filter "stranger"
    assert_empty names
  end

  test "deleted and removed messages are not searched" do
    chat = chat_with(@peter, "a hidden treasure")
    chat.messages.find_by(body: "a hidden treasure").update_columns(deleted_at: Time.current)
    chat.messages.create!(sender: @peter, body: "removed treasure").remove_for_moderation!
    filter "treasure"
    assert_empty names
  end

  test "archived chats stay out, as in the list" do
    Conversation.find_or_create_between!(@me, @martha).participant_for(@me).update!(archived_at: Time.current)
    filter "martha"
    assert_empty names
  end

  test "a blocked chat is found the same way the list shows it" do
    MessageBlock.create!(blocker: @me, blocked: @peter)
    get conversations_path
    listed = names.include?("peter_fisher")
    filter "peter"
    assert_equal listed, names.include?("peter_fisher")
  end

  test "the unread tab narrows with the search" do
    Conversation.find_or_create_between!(@me, @grace).mark_read_for!(@me)
    filter "p", filter: "unread"
    assert_equal [ "peter_fisher" ], names
    filter "g", filter: "unread"
    assert_empty names
  end

  test "the inbox page itself filters by ?q= so refresh and Back keep it" do
    get conversations_path(q: "martha")
    assert_response :success
    assert_equal [ "martha_hosts" ], names
    assert_select "aside.msg-list.is-searching"
    assert_select "input[name='q'][value='martha']"
    assert_select ".isr-clear:not([hidden])"
  end

  test "a plain visit to the filter goes to the inbox with the search" do
    get inbox_filter_path(q: "grace")
    assert_redirected_to conversations_path(q: "grace")
  end

  test "searching very fast is slowed down" do
    121.times { get inbox_filter_path(q: "pe"), headers: STREAM }
    assert_response :too_many_requests
  end
end
