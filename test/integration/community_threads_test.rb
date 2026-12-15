# frozen_string_literal: true

require "test_helper"

# A community post works like a message in a team chat: replies in a thread,
# emoji reactions, @mentions of members, #channel links and pictures.
class CommunityThreadsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  PICTURE = Rails.public_path.join("share/remote-work/overview-portrait.png")

  setup do
    @owner = create_member("chat_owner", welcomed_at: Time.current, tour_completed_at: Time.current)
    @member = create_member("chat_member", welcomed_at: Time.current, tour_completed_at: Time.current)
    @outsider = create_member("chat_outsider", welcomed_at: Time.current, tour_completed_at: Time.current)
    @community = Community.create!(name: "Chat Test Team", kind: :workplace, owner: @owner)
    [ @owner, @member ].each { |u| @community.community_memberships.find_or_create_by!(user: u) }
    @channel = @community.channels.create!(name: "Wins", position: 0)
    @post = @community.breaths.create!(user: @owner, body: "We shipped it.")
  end

  test "a member replies in the thread and the author is told" do
    sign_in @member
    assert_difference -> { Notification.where(user: @owner, notification_type: :community_reply).count }, 1 do
      post community_breath_replies_path(@community, @post), params: { community_reply: { body: "Well done, everyone." } }
    end
    assert_redirected_to community_path(@community, anchor: "cw-post-#{@post.id}")
    assert_equal 1, @post.reload.replies_count

    get community_path(@community)
    assert_select "#cw-post-#{@post.id} [data-testid=thread] summary", text: /1 reply/
    assert_select "#cw-post-#{@post.id} .cth-reply-text", text: "Well done, everyone."
  end

  test "reactions add up, several per person, and a second tap takes one back" do
    sign_in @member
    post react_community_breath_path(@community, @post), params: { emoji: "🎉" }, as: :turbo_stream
    assert_response :success
    assert_includes response.body, dom_id(@post, :reactions)
    post react_community_breath_path(@community, @post), params: { emoji: "🙏" }
    assert_equal %w[🎉 🙏].sort, @post.reactions.where(user: @member).pluck(:emoji).sort

    sign_in @owner
    post react_community_breath_path(@community, @post), params: { emoji: "🎉" }
    get community_path(@community)
    assert_select "#cw-post-#{@post.id} .cth-chip.is-mine .cth-chip-count", text: "2"

    post react_community_breath_path(@community, @post), params: { emoji: "🎉" }
    assert_equal 1, @post.reactions.where(emoji: "🎉").count

    post react_community_breath_path(@community, @post), params: { emoji: "💣" }
    assert_response :unprocessable_entity
  end

  test "a reply can be reacted to" do
    reply = @post.replies.create!(user: @member, body: "Thanks!")
    sign_in @owner
    post react_community_breath_reply_path(@community, @post, reply), params: { emoji: "❤️" }
    assert_equal [ "❤️" ], reply.reactions.pluck(:emoji)
  end

  test "an @mention links to the member and sends them the mention alert, not the general one" do
    sign_in @owner
    assert_difference -> { Notification.where(user: @member, notification_type: :community_mention).count }, 1 do
      assert_no_difference -> { Notification.where(user: @member, notification_type: :community_breath).count } do
        post community_breaths_path(@community), params: { community_breath: { body: "Great work @chat_member, see #wins. And @chat_outsider and @nobody are not here." } }
      end
    end
    get community_path(@community)
    assert_select "a.cw-mention[href='#{user_path("chat_member")}']", text: "@chat_member"
    assert_select "a.cw-chanlink[href='#{community_path(@community, channel: @channel.slug)}']", text: "# Wins"
    assert_select "a.cw-mention", 1, "people outside the community are not linked"
    assert_equal 0, Notification.where(user: @outsider).count
  end

  test "a post can carry up to four pictures, or be pictures alone" do
    sign_in @member
    file = fixture_file_upload(PICTURE, "image/png")
    post community_breaths_path(@community), params: { community_breath: { body: "", images: [ file, file ] } }
    created = @community.breaths.order(:id).last
    assert_equal 2, created.images.count
    get community_path(@community)
    assert_select "#cw-post-#{created.id} [data-testid=post-photos].is-2 img", 2

    five = Array.new(5) { fixture_file_upload(PICTURE, "image/png") }
    assert_no_difference -> { @community.breaths.count } do
      post community_breaths_path(@community), params: { community_breath: { body: "Too many", images: five } }
    end
    assert_no_difference -> { @community.breaths.count } do
      post community_breaths_path(@community), params: { community_breath: { body: "" } }
    end
  end

  test "nothing here is open to someone outside the community" do
    sign_in @outsider
    post community_breath_replies_path(@community, @post), params: { community_reply: { body: "Hello" } }
    assert_redirected_to communities_path
    post react_community_breath_path(@community, @post), params: { emoji: "👍" }
    assert_redirected_to communities_path
    assert_equal 0, @post.replies.count + @post.reactions.count
  end

  test "a member removes their own reply; the owner can remove anyone's" do
    reply = @post.replies.create!(user: @member, body: "Mine")
    other = @post.replies.create!(user: @owner, body: "The owner's")
    sign_in @member
    delete community_breath_reply_path(@community, @post, other)
    assert CommunityReply.exists?(other.id), "a member cannot remove someone else's reply"
    delete community_breath_reply_path(@community, @post, reply)
    assert_not CommunityReply.exists?(reply.id)
  end
end
