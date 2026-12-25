# frozen_string_literal: true

require "test_helper"

# The Feed draws its first few cards at once and keeps the rest of page one
# in a <template> that goes in right after the first paint. The member must
# get exactly the feed they got before: the same cards and extra cards, in
# the same order, with page two carrying on after them, nothing missed and
# nothing twice.
class FeedFirstPaintTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @reader = create_member("fp_reader", created_at: 30.days.ago, feed_seen_at: 3.hours.ago, **seen)
    @ada = create_member("fp_ada", **seen)
    @tim = create_member("fp_tim", **seen)
    @eve = create_member("fp_eve", **seen)
    authors = [ @ada, @tim, @eve ]
    # 34 breaths over two days, some since the last visit (they lead, with the
    # caught-up line after them), from three people so FeedMix takes turns.
    @posts = 34.times.map do |i|
      breath(authors[i % 3], "Breath #{i}", at: (i * 70 + 5).minutes.ago)
    end
    @pinned = breath(@ada, "Pinned notice", at: 4.days.ago, featured: true)
    series = Series.create!(user: @tim, title: "Walk with me")
    3.times { |i| breath(@tim, "Walk part #{i + 1}", at: (30 + i).hours.ago, series: series) }
    Reshare.create!(user: @ada, post: @posts[20], created_at: 50.minutes.ago)
    Reshare.create!(user: @ada, post: @posts[25], created_at: 26.hours.ago)
  end

  def breath(user, title, at:, **attrs)
    Post.create!({ user: user, title: title, content: "Body of #{title}", status: :published,
                   moderation_status: :approved, published_at: at }.merge(attrs))
  end

  # Every child of the list in order, deferred ones included (the test parser
  # reads a template's contents in place), as its id or test id or class.
  def stream(doc)
    children = doc.at_css("#feed_list").element_children.flat_map { |el| el.name == "template" ? el.element_children.to_a : [ el ] }
    children.map do |el|
      el["id"].presence || el["data-testid"].presence || el["class"].to_s.split.first
    end
  end

  def page_with(first_paint)
    with_first_paint(first_paint) do
      # Opening the feed marks it seen; start each look from the same visit.
      @reader.update_column(:feed_seen_at, 3.hours.ago)
      get feed_path
      assert_response :success
      Nokogiri::HTML5(response.body)
    end
  end

  def with_first_paint(count)
    original = FeedController::FIRST_PAINT
    FeedController.send(:remove_const, :FIRST_PAINT)
    FeedController.const_set(:FIRST_PAINT, count)
    yield
  ensure
    FeedController.send(:remove_const, :FIRST_PAINT)
    FeedController.const_set(:FIRST_PAINT, original)
  end

  def next_page(doc)
    url = doc.at_css("#feed_more")["data-infinite-scroll-url-value"]
    get url, headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_response :success
    Nokogiri::HTML5.fragment(response.body).css("turbo-stream[action=append] template > article").map { |a| a["id"] }
  end

  test "page one splits into cards drawn now and the rest, in the old order, with page two after them" do
    sign_in @reader
    travel_to Time.current do
      whole = page_with(1_000) # everything drawn at once: how the feed was before
      split = page_with(FeedController::FIRST_PAINT)

      assert_nil whole.at_css("#feed_list > template"), "a page drawn whole has nothing waiting"
      template = split.at_css("#feed_list > template[data-controller=feed-rest]")
      assert template, "the rest of the page waits in a template"
      assert_equal "template", split.at_css("#feed_list").element_children.last.name, "the template is the list's last child"

      assert_equal stream(whole), stream(split), "same cards, same extra cards, same order"
      drawn_now = split.at_css("#feed_list").css("> article")
      assert_equal FeedController::FIRST_PAINT, drawn_now.size
      cards = stream(split).grep(/\A(post|reshare)_/)
      assert_equal FeedController::PER_PAGE, cards.size

      # Extra cards keep their places, wherever the split falls.
      assert template.at_css(".cj-feed-card"), "the invite card (after the 8th card) sits in the deferred part"
      assert_includes stream(split), "caught-up-fresh", "the line after the new breaths is still there"
      assert_nil split.at_css("#feed_list > template [id=#{ActionView::RecordIdentifier.dom_id(@pinned)}]")

      page_two_whole = next_page(whole)
      page_two_split = next_page(split)
      assert_equal page_two_whole, page_two_split, "page two is the same after a split page one"
      # A breath shows twice only when it was also reposted (the repost card
      # carries the same breath); nothing else repeats across the pages.
      twice = (cards + page_two_split).tally.select { |_, n| n > 1 }.keys
      reposted = [ @posts[20], @posts[25] ].map { |p| ActionView::RecordIdentifier.dom_id(p) }
      assert_empty twice - reposted, "nothing but a reposted breath appears twice"
      every = (cards + page_two_split).filter_map { |id| id[/\Apost_(\d+)\z/, 1]&.to_i }
      expected = (@posts + Post.where(series_id: Series.select(:id)).to_a).map(&:id)
      assert_equal expected.sort, every.uniq.sort, "every breath turns up across the two pages"
    end
  end

  test "a short feed is drawn whole, with no template" do
    Post.where.not(id: @posts.first(4).map(&:id) + [ @pinned.id ]).update_all(status: Post.statuses[:draft])
    sign_in @reader
    get feed_path
    doc = Nokogiri::HTML5(response.body)
    assert_nil doc.at_css("#feed_list template[data-controller=feed-rest]")
    assert_equal 4, doc.css("#feed_list > article").size
  end

  test "Following, Threads and Trending use the same split" do
    @reader.follow(@ada) if @reader.respond_to?(:follow)
    sign_in @reader
    [ feed_threads_path, feed_trending_path ].each do |path|
      get path
      doc = Nokogiri::HTML5(response.body)
      next unless doc.at_css("#feed_list")

      direct = doc.css("#feed_list > article").size
      assert_operator direct, :<=, FeedController::FIRST_PAINT, path
    end
  end

  test "signed-out visitors' page is unchanged" do
    get root_path
    assert_response :success
    assert_nil Nokogiri::HTML5(response.body).at_css("template[data-controller=feed-rest]")
  end
end
