# frozen_string_literal: true

require "test_helper"

# Three things the founder reported from his phone:
#  1. Unread counts stayed on the badges after the thing was read.
#  2. Alerts were bulky rows.
#  3. The phone menu: an icon on every item, profile and Log out at the bottom.
class InboxAlertsSidebarTest < ActionDispatch::IntegrationTest
  APP_USER_AGENT = "Brethreign/1.0.19; Hotwire Native Android; Turbo Native Android; Mozilla/5.0 (Linux; Android 16)"

  setup do
    @ada = create_member("ada_badges")
    @ben = create_member("ben_badges")
    @cy = create_member("cy_badges")
    [ @ada, @ben, @cy ].each do |member|
      member.brethren_card.update!(church_or_assembly: "Grace Assembly", bio: "A short profile for these tests.",
                                   occupation: "Builder", whatsapp_number: "+2348012345678", email: member.email)
    end
    ConnectionRequest.create!(sender: @ada, receiver: @ben, status: :accepted)
    @chat = Conversation.find_or_create_between!(@ada, @ben)
    Notification.where(user: @ada).delete_all
  end

  # Everything sent to Ada's open pages so far in this test (the helper keeps a running list).
  def badge_broadcasts = capture_turbo_stream_broadcasts([ @ada, :badges ])

  # ── 1. Counts ──

  test "reading one alert tells the member's open pages the new count" do
    note = Notification.create!(user: @ada, actor: @ben, notifiable: @ben, notification_type: :new_follower)
    Notification.create!(user: @ada, actor: @cy, notifiable: @cy, notification_type: :new_follower)

    before = badge_broadcasts.size
    note.mark_as_read!
    assert_equal before + 1, badge_broadcasts.size
    assert_includes badge_broadcasts.last.to_html, %(data-live-badges-notifications-value="1")

    note.mark_as_read!
    assert_equal before + 1, badge_broadcasts.size, "already read: nothing to say"
  end

  test "opening the bell panel marks alerts read and tells the member's open pages" do
    2.times { |i| Notification.create!(user: @ada, actor: [ @ben, @cy ][i], notifiable: @ben, notification_type: :new_follower) }
    sign_in @ada

    streams = capture_turbo_stream_broadcasts([ @ada, :badges ]) { get popover_notifications_path }

    assert_response :success
    assert_equal 0, User.find(@ada.id).unread_notifications_count
    assert_includes streams.last.to_html, %(data-live-badges-notifications-value="0")
  end

  test "opening the alerts page counts as seeing them: rows still show as new this once, then the count is zero" do
    2.times { Notification.create!(user: @ada, actor: @ben, notifiable: @ben, notification_type: :new_follower) }
    sign_in @ada
    get notifications_path, headers: { "X-Sec-Purpose" => "prefetch" }
    assert_equal 2, @ada.notifications.unread.count, "a prefetch is not a visit"

    get notifications_path
    assert_select ".alr-row.is-unread", 2
    assert_equal 0, @ada.notifications.unread.count

    get notifications_path
    assert_select ".alr-row.is-unread", 0
    assert_select ".alr-row", 2
  end

  test "mark all read tells the member's open pages, and says nothing when there was nothing unread" do
    Notification.create!(user: @ada, actor: @ben, notifiable: @ben, notification_type: :new_follower)
    sign_in @ada

    streams = capture_turbo_stream_broadcasts([ @ada, :badges ]) { post mark_all_read_notifications_path, as: :turbo_stream }
    assert_includes streams.last.to_html, %(data-live-badges-notifications-value="0")

    before = badge_broadcasts.size
    Notification.mark_all_as_read!(@ada)
    assert_equal before, badge_broadcasts.size
  end

  test "an alert opened from the list lands on a page that already shows the lower count" do
    2.times { Notification.create!(user: @ada, actor: @ben, notifiable: @ben, notification_type: :new_follower) }
    sign_in @ada

    get visit_notification_path(@ada.notifications.first), headers: { "User-Agent" => APP_USER_AGENT }
    follow_redirect! headers: { "User-Agent" => APP_USER_AGENT }

    assert_response :success
    assert_select "body[data-native-unread-notifications='1']"
    assert_select "#unread_counts[data-live-badges-notifications-value='1']"
  end

  test "opening a chat draws the page with that chat already read, on the site and in the apps" do
    @chat.messages.create!(sender: @ben, body: "Hello Ada")
    other = Conversation.find_or_create_between!(@ada, @cy)
    other.messages.create!(sender: @cy, body: "Hello from Cy")
    sign_in @ada

    get conversations_path
    assert_select ".fc-nav-inbox .fc-count-badge", text: "2"

    get conversation_path(@chat), headers: { "User-Agent" => APP_USER_AGENT }
    assert_select ".fc-nav-inbox .fc-count-badge", text: "1"
    assert_select ".fc-menu-inbox .fc-count-badge", text: "1"
    assert_select "body[data-native-unread-messages='1']"
    assert_select "#unread_counts[data-live-badges-messages-value='1']"
  end

  test "an open chat can say a message that just arrived was read, and gets the new counts back" do
    sign_in @ada
    get conversation_path(@chat)
    assert_select "#messages[data-controller~='chat-read'][data-chat-read-url-value=?]", mark_read_conversation_path(@chat)

    @chat.messages.create!(sender: @ben, body: "Are you there?")
    assert_equal 1, User.find(@ada.id).unread_conversations_count

    streams = capture_turbo_stream_broadcasts([ @ada, :badges ]) { post mark_read_conversation_path(@chat), as: :json }

    assert_response :success
    assert_equal({ "messages" => 0, "notifications" => 0 }, response.parsed_body)
    assert_includes streams.last.to_html, %(data-live-badges-messages-value="0")
    assert_equal 0, User.find(@ada.id).unread_conversations_count
  end

  test "mark read still redirects a plain form post, and never reaches someone else's chat" do
    sign_in @ada
    post mark_read_conversation_path(@chat)
    assert_redirected_to conversation_path(@chat)

    theirs = Conversation.find_or_create_between!(@ben, @cy)
    post mark_read_conversation_path(theirs), as: :json
    assert_response :not_found
  end

  # ── 2. Alerts ──

  test "each alert is one compact row: who, what kind, the words and a short time" do
    room = Room.create!(name: "Prayer Wall", description: "x", room_type: :general, is_public: true)
    post = Post.create!(user: @ada, room: room, title: "A word", content: "Grace and peace to you all.",
                        status: :published, moderation_status: :approved)
    Notification.create!(user: @ada, actor: @ben, notifiable: @ben, notification_type: :new_follower, created_at: 3.hours.ago)
    Notification.create!(user: @ada, actor: @cy, notifiable: post, notification_type: :post_liked, created_at: 2.days.ago, read_at: 1.day.ago)
    Notification.create!(user: @ada, notifiable: post, notification_type: :post_held_for_review)
    sign_in @ada

    get notifications_path

    assert_response :success
    assert_select ".alr-row", 3
    assert_select ".alr-row.is-unread", 2
    assert_select ".alr-row.is-unread .alr-dot", 2
    assert_select ".alr-row:not(.is-unread) .alr-dot", false
    assert_select ".alr-row .alr-link[data-turbo-prefetch='false']", 3
    assert_select ".alr-row .alr-kind svg", 3
    assert_select ".alr-row .alr-av-img.is-system", 1, "an alert from Brethreign itself has its own mark"
    assert_select ".alr-text", text: "ben_badges started following you"
    assert_select ".alr-time", text: "3h"
    assert_select ".alr-acts", false, "nothing to answer on these"
  end

  test "a pending connection request can be accepted or declined in its row, and only while it is pending" do
    request = ConnectionRequest.create!(sender: @cy, receiver: @ada)
    assert Notification.exists?(user: @ada, notification_type: :connection_request, notifiable: request)
    sign_in @ada

    get notifications_path
    assert_select ".alr-row.has-acts .alr-acts form[action=?] button.alr-act.is-yes", accept_connection_request_path(request, format: :html), text: "Accept"
    assert_select ".alr-row.has-acts .alr-acts form[action=?] button.alr-act", decline_connection_request_path(request, format: :html), text: "Decline"

    post accept_connection_request_path(request, format: :html),
         headers: { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => notifications_url }
    assert_redirected_to notifications_url
    assert request.reload.accepted?

    follow_redirect!
    assert_select ".alr-acts", false
    assert_select ".alr-text", text: "cy_badges wants to know you more"
  end

  test "declining from the row works too" do
    request = ConnectionRequest.create!(sender: @cy, receiver: @ada)
    sign_in @ada

    post decline_connection_request_path(request, format: :html), headers: { "Referer" => notifications_url }

    assert_redirected_to notifications_url
    assert request.reload.declined?
  end

  # ── 3. The phone menu ──

  test "every item in the account menu has an icon" do
    sign_in @ada
    get feed_path

    assert_select ".sdm-menu .eg-menu-item", minimum: 20 do |items|
      items.each do |item|
        assert item.css("svg, img, .sdm-me-img").any?, "no icon on: #{item.text.squish}"
      end
    end
  end

  test "profile and Log out sit at the bottom of the menu, under a line, and nowhere else in it" do
    sign_in @ada
    get feed_path

    assert_select ".sdm-menu > .sdm-scroll + .sdm-foot"
    assert_select ".sdm-foot a.sdm-me[href=?]", user_path(@ada.username) do
      assert_select ".sdm-me-name", text: @ada.display_name
    end
    assert_select ".sdm-foot form[action=?] button[data-native-action='sign-out']", destroy_user_session_path, text: /Log out/ do
      assert_select "svg"
    end
    assert_select ".sdm-foot .eg-menu-item", 2
    assert_select ".sdm-scroll a[href=?]", user_path(@ada.username), false
    assert_select ".sdm-scroll form[action=?]", destroy_user_session_path, false
    assert_select "[data-native-action='sign-out']", 1

    stylesheet = Rails.root.join("app/assets/stylesheets/evergreen_feed.css").read
    assert_match(/\.sdm-foot \{[^}]*border-top: 1px solid/, stylesheet, "the line above profile and Log out")
  end

  test "Log out in the menu signs the member out" do
    sign_in @ada
    delete destroy_user_session_path
    get conversations_path
    assert_redirected_to new_user_session_path
  end

  test "the logout icon exists" do
    assert_includes IconHelper::ICONS.keys, "logout"
  end
end
