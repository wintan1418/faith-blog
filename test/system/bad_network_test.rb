# frozen_string_literal: true

require "application_system_test_case"

# "Sometimes when the network is bad it fails too." A send that failed used to
# do nothing visible. Now the member is told, keeps what they wrote, and can
# try again once the connection is back (network_status.js).
class BadNetworkTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  APP_USER_AGENT = "Brethreign/1.0.17; Hotwire Native Android; Turbo Native Android; " \
                   "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) " \
                   "Version/4.0 Chrome/133.0.0.0 Mobile Safari/537.36"

  driven_by :selenium, using: :headless_chrome, screen_size: [ 412, 900 ], options: { name: :android_bad_network } do |options|
    options.add_argument("--user-agent=#{APP_USER_AGENT}")
  end

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("net_me", **seen)
    @friend = create_member("net_friend", **seen)
    @chat = Conversation.find_or_create_between!(@me, @friend)
    Message.create!(conversation: @chat, sender: @friend, body: "Hello brother", created_at: 1.hour.ago)
    login_as @me, scope: :user
  end

  teardown do
    network(offline: false)
    Warden.test_reset!
  end

  def network(offline:)
    browser = page.driver.browser
    browser.execute_cdp("Network.enable")
    browser.execute_cdp("Network.emulateNetworkConditions", offline: offline, latency: 0,
                        downloadThroughput: -1, uploadThroughput: -1)
  end

  test "a message that can't send says so, keeps the words, and Try again sends it" do
    visit conversation_path(@chat)
    words = "Thank you so much, I'll call you tonight"
    find("#new_message textarea").fill_in(with: words)

    network(offline: true)
    # The offline notice must never cover Send.
    page.execute_script("window.dispatchEvent(new Event('offline'))")
    assert_selector ".fc-net-toast[data-kind='offline']"
    find("#new_message [data-dm-composer-target='sendBtn']").click

    assert_selector ".fc-net-toast[data-kind='error']", text: "Couldn't send", wait: 10
    assert_equal words, find("#new_message textarea").value, "what they wrote is still there"
    assert_no_selector "#messages", text: words
    assert_equal 0, @chat.messages.where(body: words).count

    network(offline: false)
    find(".fc-net-toast-retry").click

    assert_selector "#messages", text: words, wait: 10
    assert_equal 1, @chat.messages.where(body: words).count
    assert_selector ".fc-net-toast", visible: false
  end

  test "going offline and back shows a small notice, then gets out of the way" do
    visit conversation_path(@chat)
    network(offline: true)
    page.execute_script("window.dispatchEvent(new Event('offline'))")
    assert_selector ".fc-net-toast[data-kind='offline']", text: "You're offline"

    network(offline: false)
    page.execute_script("window.dispatchEvent(new Event('online'))")
    assert_selector ".fc-net-toast[data-kind='ok']", text: "Back online"
    assert_selector ".fc-net-toast", visible: false, wait: 5
  end
end
