# frozen_string_literal: true

require "test_helper"

# Community cards preview the latest open message, quiet channels offer openers,
# the inbox row has swipe actions, and a new message brings an archived chat back.
class UiEnhancementsTest < ActionDispatch::IntegrationTest
  def member(name)
    User.create!(username: name, email: "#{name}@example.com", password: "password123", password_confirmation: "password123")
  end

  setup do
    @me = member("uie_me")
    @friend = member("uie_friend")
    @group = Community.create!(owner: @friend, name: "Harbour")
    CommunityMembership.create!(community: @group, user: @me)
  end

  test "a community card shows the latest message and members' faces" do
    CommunityBreath.create!(community: @group, user: @friend, body: "See you Thursday")
    sign_in @me
    get communities_path

    assert_select "[data-testid=community-card-latest]", text: /See you Thursday/
    assert_select ".cxi-faces .cxi-face", minimum: 1
  end

  test "a private channel's message never shows on the card" do
    CommunityBreath.create!(community: @group, user: @friend, body: "Open hello")
    secret = @group.channels.create!(name: "Leaders", private: true)
    CommunityBreath.create!(community: @group, user: @friend, channel: secret, body: "Private plans")
    sign_in @me
    get communities_path

    assert_select "[data-testid=community-card-latest]", text: /Open hello/
    assert_no_match "Private plans", response.body
  end

  test "an empty channel offers openers to tap" do
    sign_in @me
    get community_path(@group)

    assert_select "[data-testid=channel-starters] .csl-starter", 3
  end

  test "inbox rows carry swipe actions, and a new message brings an archived chat back" do
    chat = Conversation.find_or_create_between!(@me, @friend)
    chat.messages.create!(sender: @friend, body: "Hi there")
    sign_in @me
    get conversations_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(chat, :inbox_row)} [data-testid=swipe-archive]"
    assert_select "[data-testid=swipe-read]"

    post archive_conversation_path(chat)
    get conversations_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(chat, :inbox_row)}", 0

    chat.messages.create!(sender: @friend, body: "Are you there?")
    get conversations_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(chat, :inbox_row)}", 1
  end
end
