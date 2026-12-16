# frozen_string_literal: true

require "test_helper"

# Sending from the message box and a thread's reply box happens without a
# page load: the words appear at once and the server's answer confirms them.
# When a message can't go, the reason comes back to the spot under the box
# rather than as a redirect that reloads the whole channel.
class CommunitySendTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @owner, @member = %w[cs_owner cs_member].map do |name|
      create_member(name, welcomed_at: Time.current, tour_completed_at: Time.current)
    end
    @community = Community.create!(name: "Send Works", kind: :church, owner: @owner)
    @community.community_memberships.create!(user: @owner, role: :owner)
    @community.community_memberships.create!(user: @member, role: :member)
    @post = @community.breaths.create!(user: @owner, body: "Morning, team.")
    sign_in @member
  end

  test "a message from the box comes back as one new post in place" do
    assert_difference -> { @community.breaths.count }, 1 do
      post community_breaths_path(@community), params: { live: 1, community_breath: { body: "On my way" } }, as: :turbo_stream
    end
    assert_response :success
    assert_select "turbo-stream[action=append][target=cw-posts]"
  end

  test "a message to a leaders-only channel is refused under the box, not by a reload" do
    channel = @community.channels.create!(name: "News", posting: "leaders")
    assert_no_difference -> { @community.breaths.count } do
      post community_breaths_path(@community), params: { live: 1, community_breath: { body: "Hi", channel: channel.slug } }, as: :turbo_stream
    end
    assert_response :forbidden
    assert_select "turbo-stream[action=update][target=cm-compose-error]", text: /Only the owner/
  end

  test "an empty message is refused under the box" do
    post community_breaths_path(@community), params: { live: 1, community_breath: { body: "" } }, as: :turbo_stream
    assert_response :unprocessable_content
    assert_select "turbo-stream[action=update][target=cm-compose-error]"
  end

  test "an empty reply is refused under its own reply box" do
    post community_breath_replies_path(@community, @post), params: { community_reply: { body: "" } }, as: :turbo_stream
    assert_response :unprocessable_content
    assert_select "turbo-stream[action=update][target=?]", "reply-error-#{@post.id}"
  end

  test "the channel page carries what an instant send draws" do
    get community_path(@community)
    assert_select "template#community-pending"
    assert_select "template#community-pending-reply"
    assert_select "#cm-compose[data-controller~=community-send]"
    assert_select "#cm-compose-error"
  end
end
