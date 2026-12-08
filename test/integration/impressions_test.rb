# frozen_string_literal: true

require "test_helper"

# Breath impressions: what the feed sends (POST /impressions) and the post
# page both count each viewer once per breath per day.
class ImpressionsTest < ActionDispatch::IntegrationTest
  include ImpressionsHelper

  BROWSER = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

  setup do
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    @author = create_member("views_author")
    @reader = create_member("views_reader")
    room = Room.create!(name: "Views Room", description: "x", room_type: :general, is_public: true)
    @a = Post.create!(user: @author, room: room, title: "First", content: "one", status: :published)
    @b = Post.create!(user: @author, room: room, title: "Second", content: "two", status: :published)
  end

  teardown { Rails.cache = @original_cache }

  def see(*posts, ua: BROWSER)
    post impressions_path, params: { ids: posts.map(&:id) }, as: :json, headers: { "User-Agent" => ua }
  end

  test "a batch counts each breath once per viewer per day" do
    sign_in @reader
    see @a, @b
    assert_response :no_content
    assert_equal [ 1, 1 ], [ @a.reload.views_count, @b.reload.views_count ]

    see @a, @b # scrolled past again
    assert_equal [ 1, 1 ], [ @a.reload.views_count, @b.reload.views_count ]

    travel Post::VIEW_WINDOW + 1.minute do
      see @a
    end
    assert_equal 2, @a.reload.views_count
  end

  test "authors seeing their own breaths don't count, guests do, bots don't" do
    sign_in @author
    see @a
    assert_equal 0, @a.reload.views_count

    sign_out @author
    see @a
    assert_equal 1, @a.reload.views_count, "a guest's view counts"

    see @b, ua: "Googlebot/2.1 (+http://www.google.com/bot.html)"
    assert_equal 0, @b.reload.views_count
  end

  test "seeing it on the feed and then opening it counts once" do
    sign_in @reader
    see @a
    get post_path(@a), headers: { "User-Agent" => BROWSER }
    assert_equal 1, @a.reload.views_count
  end

  test "junk input is ignored without an error" do
    sign_in @reader
    post impressions_path, params: { ids: [ "x", -4, 0 ] }, as: :json, headers: { "User-Agent" => BROWSER }
    assert_response :no_content
    post impressions_path, params: { nope: 1 }, as: :json, headers: { "User-Agent" => BROWSER }
    assert_response :no_content
  end

  test "the card shows a compact view count, and none at zero" do
    @a.update_columns(views_count: 1234)
    sign_in @reader
    get feed_path, headers: { "User-Agent" => BROWSER }
    assert_select "##{ActionView::RecordIdentifier.dom_id(@a, :reaction_summary)} .fc-breath-views[title=?]", "1,234 views", text: /1.2K/
    assert_select "##{ActionView::RecordIdentifier.dom_id(@b, :reaction_summary)} .fc-breath-views", count: 0
  end

  test "compact counts read like X" do
    assert_equal [ "0", "999", "1K", "1.2K", "34.5K", "999K", "1.2M", "120M" ],
                 [ 0, 999, 1000, 1234, 34_567, 999_999, 1_234_567, 120_000_000 ].map { |n| compact_count(n) }
  end
end
