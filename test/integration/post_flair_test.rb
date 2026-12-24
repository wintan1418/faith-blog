# frozen_string_literal: true

require "test_helper"

# Flair on breaths: picked in the composer, shown as a chip on the card and
# the breath page, and a feed filter (Prayer comes from prayer status).
class PostFlairTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @reader = create_member("flreader")
    @ada    = create_member("flada")
  end

  def breath(user, text, at: 1.hour.ago, **attrs)
    Post.create!(user: user, content: text, status: :published, moderation_status: :approved, published_at: at, **attrs)
  end

  def doc = Nokogiri::HTML(response.body)

  test "flair is optional and only takes known values" do
    assert breath(@ada, "No flair").flair.nil?
    assert breath(@ada, "A role", flair: :hiring).flair_hiring?
    post = Post.new(user: @ada, content: "x", status: :published, flair: "bragging")
    assert_not post.valid?
    assert post.errors[:flair].any?
  end

  test "with_flair filters by flair, and prayer means prayer requests" do
    hiring = breath(@ada, "Hiring a designer", flair: :hiring)
    win    = breath(@ada, "Got the job", flair: :win)
    prayer = breath(@ada, "Please pray for my mum", prayer_status: :prayer_pending)
    assert_equal [ hiring ], Post.with_flair("hiring").to_a
    assert_equal [ win ], Post.with_flair(:win).to_a
    assert_equal [ prayer ], Post.with_flair("prayer").to_a
    assert_empty Post.with_flair("nonsense")
  end

  test "the composer offers the flairs and saves the one picked" do
    sign_in @reader
    get new_post_path
    picks = doc.css(".bflair-pick input[type=radio][name='post[flair]']").map { |i| i["value"] }
    assert_equal Post::FLAIRS.map(&:key), picks

    post posts_path, params: { post: { content: "We're hiring a Rails developer", status: "published", flair: "hiring" } }
    assert_equal "hiring", @reader.posts.order(:id).last.flair

    post posts_path, params: { post: { content: "Just a thought", status: "published", flair: "" } }
    assert_nil @reader.posts.order(:id).last.flair
  end

  test "a card shows its flair as a chip that opens the filtered feed" do
    hiring = breath(@ada, "Hiring a junior designer", flair: :hiring)
    sign_in @reader
    get feed_path
    chip = doc.at_css("##{ActionView::RecordIdentifier.dom_id(hiring)} .bflair")
    assert chip, "the card carries its flair"
    assert_includes chip.text, "Hiring"
    assert_equal feed_path(flair: "hiring"), chip["href"]

    get post_path(hiring)
    assert doc.at_css(".bflair-row--page .bflair--hiring"), "the breath page shows the flair too"
  end

  test "the flair filter shows only breaths with that flair" do
    hiring = breath(@ada, "Hiring a product manager", flair: :hiring)
    plain  = breath(@ada, "A plain breath")
    sign_in @reader
    get feed_path(flair: "hiring")
    ids = doc.css("#feed_list article[id^=post_]").map { |a| a["id"] }
    assert_includes ids, ActionView::RecordIdentifier.dom_id(hiring)
    assert_not_includes ids, ActionView::RecordIdentifier.dom_id(plain)
    active = doc.at_css(".bflair-filter .bflair-filter-opt.is-active")
    assert_includes active.text, "Hiring"
  end

  test "an empty flair filter says so with an illustration" do
    sign_in @reader
    get feed_path(flair: "resource")
    empty = doc.at_css("[data-testid=empty-feed]")
    assert empty
    assert empty.at_css("svg.es-art")
    assert_includes empty.text, "No Resource breaths yet"
  end

  test "an unknown flair is ignored" do
    sign_in @reader
    get feed_path(flair: "nope")
    assert_response :success
    assert_nil doc.at_css(".bflair-filter")
  end
end
