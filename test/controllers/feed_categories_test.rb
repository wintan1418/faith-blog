# frozen_string_literal: true

require "test_helper"

# "Make your feed yours": category chips above the feed, and a mix saved to the account.
class FeedCategoriesTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    pw = "Pw-#{SecureRandom.hex(8)}"
    @reader = User.create!(username: "cat_reader", email: "cat_reader@example.com", password: pw)
    @author = User.create!(username: "cat_author", email: "cat_author@example.com", password: pw)
    User.create!(username: "cat_boss", email: "cat_boss@example.com", password: pw, role: :super_admin)

    plain = Room.create!(name: "Cat Lounge", description: "x", room_type: :general, is_public: true)
    married = Room.create!(name: "The Married Room", slug: "the-married-room", description: "x", room_type: :general, is_public: true)
    @member_post = breath("A member breath", room: plain)
    @family_post = breath("Ten years married", room: married)
    @style_post = BotPages.post!(:style, title: "Kaftan styles", html: "<p>Fabrics.</p>", tags: "style")
    @style_post.update_columns(moderation_status: Post.moderation_statuses[:approved], published_at: 2.hours.ago)

    sports = BotSource.create!(bot: "sports", name: "Example Sport", url: "https://sport.example.org/rss")
    world = BotSource.create!(bot: "news", topic: "world", name: "Example World", url: "https://world.example.org/rss")
    africa = BotSource.create!(bot: "news", topic: "nigeria", name: "Example Africa", url: "https://africa.example.org/rss")
    piece(sports, "Cup final goes to penalties")
    piece(world, "Summit ends with a deal")
    piece(africa, "Lagos opens a new rail line")
    sign_in @reader
  end

  def breath(title, room:)
    Post.create!(user: @author, room: room, title: title, content: "Body of #{title}", status: :published,
                 moderation_status: :approved, published_at: 3.hours.ago)
  end

  def piece(source, title)
    BotItem.create!(bot_source: source, bot: source.bot, topic: source.topic, title: title, summary: "A summary.",
                    url: "https://x.example.org/#{SecureRandom.hex(4)}", url_digest: SecureRandom.hex(16),
                    status: :live, published_at: 1.hour.ago)
  end

  # Only the stream's cards (the sidebar lists trending breaths too).
  def list = css_select("#feed_list").text

  test "the feed shows a chip for every category, with All selected" do
    get feed_path

    assert_response :success
    assert_select ".fcat-chip", FeedCategories::ALL.size + 1
    assert_select ".fcat-chip.is-active", text: "All"
    assert_select "dialog.fcat-sheet input[name='categories[]']", FeedCategories::ALL.size
  end

  test "People shows members' posts only: no pages, no updates" do
    get feed_path(c: "people")

    assert_select ".fcat-chip.is-active", text: "People"
    assert_includes list, "A member breath"
    assert_includes list, "Ten years married"
    assert_not_includes list, "Kaftan styles"
    assert_not_includes list, "Cup final"
  end

  test "a bot page's posts sit under its topic" do
    get feed_path(c: "style")

    assert_includes list, "Kaftan styles"
    assert_not_includes list, "A member breath"
  end

  test "a room's posts sit under the room's category" do
    get feed_path(c: "family")

    assert_includes list, "Ten years married"
    assert_not_includes list, "A member breath"
  end

  test "Sports brings in the sports updates even with no posts" do
    get feed_path(c: "sports")

    assert_includes list, "Cup final goes to penalties"
    assert_not_includes list, "Summit ends"
  end

  test "News has sub-tabs that narrow to one topic" do
    get feed_path(c: "news")
    assert_select ".fcat-sub", FeedCategories::NEWS_TOPICS.size
    assert_includes list, "Summit ends with a deal"
    assert_includes list, "Lagos opens a new rail line"

    get feed_path(c: "news", t: "africa")
    assert_select ".fcat-sub.is-active", text: "Africa"
    assert_includes list, "Lagos opens a new rail line"
    assert_not_includes list, "Summit ends"
  end

  test "an unknown category is ignored" do
    get feed_path(c: "nonsense")

    assert_response :success
    assert_select ".fcat-chip.is-active", text: "All"
    assert_includes list, "A member breath"
  end

  test "saving a mix filters the main feed and survives the next visit" do
    patch settings_feed_path, params: { mode: "mix", categories: %w[style family bogus] }

    assert_redirected_to feed_path
    assert_equal %w[style family], @reader.reload.feed_categories

    get feed_path
    assert_select ".fcat-chip.is-active", text: "My mix"
    assert_select ".fcat-tune.is-on"
    assert_includes list, "Kaftan styles"
    assert_includes list, "Ten years married"
    assert_not_includes list, "A member breath"
    assert_not_includes list, "Cup final"
  end

  test "just people, and back to everything" do
    patch settings_feed_path, params: { mode: "people", categories: %w[style] }
    assert_equal %w[people], @reader.reload.feed_categories

    patch settings_feed_path, params: { mode: "everything" }
    assert_equal [], @reader.reload.feed_categories

    patch settings_feed_path, params: { mode: "mix", categories: FeedCategories::KEYS }
    assert_equal [], @reader.reload.feed_categories, "every category picked is the same as everything"
  end

  test "a chip still works while a mix is saved, and shows that category whatever the mix" do
    @reader.update!(feed_categories: %w[people])

    get feed_path(c: "style")

    assert_includes list, "Kaftan styles"
    assert_not_includes list, "A member breath"
  end

  test "paging keeps the category" do
    room = Room.create!(name: "Cat Busy", description: "x", room_type: :general, is_public: true)
    25.times { |i| breath("Extra #{i}", room: room) }

    get feed_path(c: "people")
    assert_match(/data-infinite-scroll-url-value="[^"]*c=people/, response.body)

    get feed_path(c: "people", page: 2), as: :turbo_stream
    assert_response :success
    assert_not_includes list, "Kaftan styles"
  end

  test "feed cards carry their category label" do
    get feed_path

    assert_select ".fcat-label", text: "Style"
    assert_select ".fcat-label", text: "Family"
    assert_select ".fcat-label", text: "People"
  end

  test "someone signed out can't save a mix" do
    sign_out @reader
    patch settings_feed_path, params: { mode: "people" }

    assert_redirected_to new_user_session_path
  end
end
