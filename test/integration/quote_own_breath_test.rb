# frozen_string_literal: true

require "test_helper"

# You can quote your own breath (to add a thought, or @mention people to call
# them to it). A plain repost of your own breath stays off.
class QuoteOwnBreathTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @writer = create_member("quote_own_writer", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i)
    @friend = create_member("quote_own_friend")
    @breath = Post.create!(user: @writer, content: "1/30 Master, where dwellest thou?", status: :published,
                           moderation_status: :approved, published_at: 1.hour.ago)
    sign_in @writer
  end

  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "my own breath offers Quote, not a plain repost" do
    get post_path(@breath)

    assert_select "##{ActionView::RecordIdentifier.dom_id(@breath, :reshare)} a[href=?]", new_post_path(quote: @breath.id),
                  text: /Quote your breath/
    assert_select "##{ActionView::RecordIdentifier.dom_id(@breath, :reshare)} form", count: 0
  end

  test "the composer opens with my own breath embedded" do
    get new_post_path(quote: @breath.id)

    assert_response :success
    assert_select "input[name='post[quoted_post_id]'][value=?]", @breath.id.to_s
  end

  test "I can quote my own breath and mention someone, who is told" do
    assert_difference -> { @writer.posts.count }, 1 do
      post posts_path, params: { post: { content: "Start here, @quote_own_friend. Come and see.", kind: "breath",
                                         prayer_status: "not_a_prayer", status: "published", quoted_post_id: @breath.id } }
    end

    quote = @writer.posts.order(:id).last
    assert_equal @breath.id, quote.quoted_post_id
    assert @friend.notifications.where(notification_type: :mentioned).exists?, "the person I mentioned gets an alert"
    assert_not @writer.notifications.where(notification_type: :post_reshared).exists?, "I'm not told I quoted myself"
  end

  test "editing a breath can't make it quote itself" do
    patch post_path(@breath), params: { post: { content: "1/30 Master, where dwellest thou?", quoted_post_id: @breath.id } }

    assert_not_equal @breath.id, @breath.reload.quoted_post_id
  end

  test "a plain repost of my own breath is still refused" do
    assert_no_difference -> { Reshare.count } do
      post post_reshare_path(@breath)
    end
  end
end
