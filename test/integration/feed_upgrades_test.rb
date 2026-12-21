# frozen_string_literal: true

require "test_helper"

# The Dec 2026 feed upgrades: the best reply under a breath, the faces of
# people praying, the quiet action row with counts, "You're all caught up",
# the long-read resume link, loading cards and what the time dividers read.
class FeedUpgradesTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @reader = create_member("fureader")
    @ada    = create_member("fuada")
    @tim    = create_member("futim")
    @room   = Room.create!(name: "Upgrades Room", description: "x", room_type: :general, is_public: true)
  end

  def breath(user, title, at: 1.hour.ago, **attrs)
    Post.create!(user: user, room: @room, title: title, content: "Body of #{title}", status: :published,
                 moderation_status: :approved, published_at: at, **attrs)
  end

  def reply(post, user, text, likes: 0, **attrs)
    Comment.create!(post: post, user: user, content: text, moderation_status: :approved, **attrs).tap do |c|
      c.update_column(:likes_count, likes)
    end
  end

  def card_for(post) = Nokogiri::HTML(response.body).at_css("##{ActionView::RecordIdentifier.dom_id(post)}")

  test "the best reply under a breath is the most liked one, with the reply count" do
    post = breath(@ada, "Grace notes")
    reply(post, @tim, "First thought", likes: 1)
    reply(post, @reader, "This made me cry, thank you", likes: 5)
    reply(post, @tim, "Amen", likes: 0)
    sign_in @reader

    get feed_path
    peek = card_for(post).at_css("[data-testid=top-reply]")
    assert peek, "the best reply shows under the breath"
    assert_includes peek.text, "This made me cry"
    assert_includes peek.at_css(".fu-reply-more").text, "See all 3 replies"
    assert_equal ActionView::RecordIdentifier.dom_id(post, :thread), peek["data-thread-toggle-frame-value"]
  end

  test "a held reply, a deleted reply or a blocked person's reply is never the peek" do
    post = breath(@ada, "Held back")
    reply(post, @tim, "Held reply", likes: 9, moderation_status: :pending_review)
    reply(post, @tim, "Deleted reply", likes: 8).update_column(:deleted_at, Time.current)
    blocked = create_member("fublocked")
    reply(post, blocked, "Blocked reply", likes: 7)
    reply(post, @ada, "Visible reply", likes: 1)
    MessageBlock.create!(blocker_id: @reader.id, blocked_id: blocked.id)
    sign_in @reader

    get feed_path
    peek = card_for(post).at_css("[data-testid=top-reply]")
    assert_includes peek.text, "Visible reply"
  end

  test "the hidden author of an anonymous breath shows as Anonymous (author) in the peek" do
    post = breath(@ada, "Secret story", anonymous: true)
    reply(post, @ada, "Thank you all", likes: 4)
    sign_in @reader

    get feed_path
    peek = card_for(post).at_css("[data-testid=top-reply]")
    assert_includes peek.text, "Anonymous (author)"
    assert_not_includes peek.text, @ada.display_name.to_s
    assert_nil peek.at_css("img")
  end

  test "best replies load in one query for the whole page" do
    5.times do |i|
      post = breath(@ada, "Batch #{i}", at: (i + 1).hours.ago)
      reply(post, @tim, "Reply #{i}", likes: i)
    end
    sign_in @reader

    sqls = []
    callback = ->(*, payload) { sqls << payload[:sql] if payload[:sql].include?(%("comments")) }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get feed_path }
    assert_equal 5, Nokogiri::HTML(response.body).css("[data-testid=top-reply]").size
    per_post = sqls.count { |sql| sql.match?(/FROM "comments" WHERE "comments"\."post_id" = /) }
    assert_equal 0, per_post, "no reply query per card"
    assert_equal 1, sqls.count { |sql| sql.include?("DISTINCT ON (comments.post_id)") }
  end

  test "a prayer request shows the faces of people praying in a gold chip" do
    ask = breath(@ada, "Pray for my mum", prayer_status: :prayer_pending)
    PrayerIntercession.create!(post: ask, user: @tim)
    PrayerIntercession.create!(post: ask, user: create_member("fuzoe"))
    sign_in @reader

    get feed_path
    chip = card_for(ask).at_css("[data-testid=praying-count]")
    assert_includes chip["class"], "fu-praying"
    assert_equal 2, chip.css(".fu-face").size
    assert_match(/2\s+praying/, chip.text.squish)
    assert card_for(ask).at_css(".eg-pray-big"), "the I'm praying button is still there"
  end

  test "the action row keeps every action, its labels and shows counts" do
    post = breath(@ada, "Counted")
    reply(post, @tim, "One")
    post.update_columns(likes_count: 12, reshares_count: 3)
    sign_in @reader

    get feed_path
    row = card_for(post).at_css("footer.fc-breath-actions.fu-actions")
    assert row
    labels = row.css(".fc-react-label, .fc-action-label").map { |e| e.text.strip }
    assert_equal %w[Like Comment Repost Share], labels
    assert_equal %w[12 1 3], row.css(".fu-count").map { |e| e.text.strip }
    assert row.at_css("##{ActionView::RecordIdentifier.dom_id(post, :reaction_summary)}"), "who reacted sits in the row"
  end

  test "breaths since the last visit end with You're all caught up and a verse" do
    @reader.update_column(:feed_seen_at, 2.hours.ago)
    fresh = breath(@ada, "Fresh one", at: 30.minutes.ago)
    old   = breath(@tim, "Older one", at: 5.hours.ago)
    sign_in @reader

    get feed_path
    doc = Nokogiri::HTML(response.body)
    caught = doc.at_css("[data-testid=caught-up-fresh]")
    assert caught
    assert_includes caught.text, "You're all caught up"
    reference, verse = FeedUpgradesHelper::CAUGHT_UP_VERSES[Time.zone.today.yday % FeedUpgradesHelper::CAUGHT_UP_VERSES.size]
    assert_includes caught.text, reference
    assert_includes caught.text, verse
    assert_equal "#feed_older", caught.at_css(".fu-caught-btn")["href"]
    order = doc.css("#feed_list > *").map { |e| e["id"] || e["data-testid"] }
    assert_operator order.index(ActionView::RecordIdentifier.dom_id(fresh)), :<, order.index("caught-up-fresh")
    assert_operator order.index("caught-up-fresh"), :<, order.index(ActionView::RecordIdentifier.dom_id(old))
    assert_equal "true", card_for(fresh)["data-fresh"]
  end

  test "no caught-up line in the middle when nothing is new" do
    @reader.update_column(:feed_seen_at, 1.minute.ago)
    breath(@ada, "Seen already", at: 3.hours.ago)
    sign_in @reader

    get feed_path
    assert_select "[data-testid=caught-up-fresh]", 0
    assert_select "[data-testid=caught-up-end]", 1
  end

  test "every card carries its time for the dividers and the list turns them on" do
    post = breath(@ada, "Timed", at: 3.hours.ago)
    sign_in @reader

    get feed_path
    assert_select "#feed_list[data-controller~=feed-dividers]"
    assert_equal (post.published_at.to_f * 1000).to_i, card_for(post)["data-feed-at"].to_i

    get feed_trending_path
    assert_select "#feed_list[data-controller~=feed-dividers]", 0
  end

  test "a long read offers to continue where you stopped, and its page keeps track" do
    long = breath(@ada, "A long walk", long_form: true, content: "Word " * 900)
    sign_in @reader

    get feed_path
    resume = card_for(long).at_css("[data-testid=read-resume]")
    assert resume
    assert resume.key?("hidden"), "hidden until this device has progress"
    assert_equal long.id.to_s, resume["data-read-progress-id-value"]

    get post_path(long)
    assert_select ".post-body[data-controller~=read-progress][data-read-progress-mode-value=page]"
  end

  test "feed photos fade in and the next page waits behind loading cards" do
    25.times { |i| breath(@ada, "Many #{i}", at: (i + 1).hours.ago) }
    photo = breath(@ada, "With a photo", at: 10.minutes.ago)
    photo.images.attach(io: Rails.root.join("public/icon.png").open, filename: "icon.png", content_type: "image/png")
    sign_in @reader

    get feed_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(photo)} img.fc-breath-media-image[data-controller=img-fade]"
    assert_select "#feed_more .fu-skel-card", 2
    assert_select "#feed_more .fu-skel-photo", 1
  end

  test "the last page ends with You're all caught up in place of the loader" do
    25.times { |i| breath(@ada, "Paged #{i}", at: (i + 1).hours.ago) }
    sign_in @reader

    get feed_path
    next_url = Nokogiri::HTML(response.body).at_css("#feed_more")["data-infinite-scroll-url-value"]
    get next_url, headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_includes response.body, %(<turbo-stream action="replace" target="feed_more">)
    assert_includes response.body, "caught-up-end"
  end

  # The texts were checked word for word against the app's KJV when written
  # (the test database has no Bible text, and the fallback goes online).
  test "every caught-up verse has a reference the app knows" do
    FeedUpgradesHelper::CAUGHT_UP_VERSES.each do |reference, text|
      assert Scripture::Reference.parse(reference), reference
      assert_operator text.length, :<, 140, "short enough for the line: #{reference}"
      assert_no_match(/\u2014/, text)
    end
  end

  test "a like updates the count on the heart straight away" do
    post = breath(@ada, "Love it")
    sign_in @reader

    post likes_path(likeable_type: "Post", likeable_id: post.id), params: { reaction_emoji: "❤️" },
                                                                   headers: { "Accept" => "text/vnd.turbo-stream.html" }
    fragment = Nokogiri::HTML(response.body)
    assert_equal "1", fragment.at_css(".fc-react-btn .fu-count")&.text&.strip
  end
end
