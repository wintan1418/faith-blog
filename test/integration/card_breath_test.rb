# frozen_string_literal: true

require "test_helper"

# Card breath: a short breath shown on a designed card in the feed and on its page.
class CardBreathTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @writer = create_member("card_writer", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i)
    sign_in @writer
  end

  teardown { ENV.delete("AI_MODERATION_STUB") }

  def publish(**post)
    post posts_path, params: { post: { content: "Jesus brought the substance.", kind: "breath", prayer_status: "not_a_prayer",
                                       status: "published" }.merge(post) }
    @writer.posts.order(:id).last
  end

  test "the composer offers Short, Card and Long" do
    get new_post_path

    assert_select ".eg-cmp-length-opt", 3
    assert_select ".eg-cmp-length-opt[data-card=true][title='A short thought on a card']", text: "Card"
    assert_select "input[name='post[card]'][value=false]"
  end

  test "a card breath is drawn as a card in the feed and on its page" do
    breath = publish(card: "true")
    assert breath.card?

    get feed_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(breath)} .fc-breath-body.cbreath", text: /Jesus brought the substance/

    get post_path(breath)
    assert_select ".post-body.cbreath", text: /Jesus brought the substance/
  end

  test "an ordinary short breath is not a card" do
    breath = publish
    assert_not breath.card?

    get feed_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(breath)} .cbreath", count: 0
  end

  test "a card in a series carries its part and the series name" do
    series = @writer.series.create!(title: "Come and see")
    first = Post.create!(user: @writer, card: true, content: "1/2 Where dwellest thou?", status: :published,
                         moderation_status: :approved, series: series, series_position: 1)
    Post.create!(user: @writer, card: true, content: "2/2 Come and see.", status: :published,
                 moderation_status: :approved, series: series, series_position: 2)

    get feed_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(first)} a.cbreath-series[href=?]", series_path(series),
                  text: /Part 1 of 2 · Come and see/
  end

  test "a long breath, a prayer or a thread can't be a card" do
    long = publish(card: "true", long_form: "true", title: "A longer piece", content: "Long words. " * 60)
    assert long.long_form?
    assert_not long.card?

    prayer = publish(card: "true", prayer_status: "prayer_pending", content: "Please pray with me.")
    assert_not prayer.card?

    thread = publish(card: "true", kind: "thread", title: "An open thread", content: "What do you think?")
    assert_not thread.card?
  end

  test "editing can turn the card on and off" do
    breath = publish
    patch post_path(breath), params: { post: { content: "Jesus brought the substance.", card: "true" } }
    assert breath.reload.card?

    patch post_path(breath), params: { post: { content: "Jesus brought the substance.", card: "false" } }
    assert_not breath.reload.card?
  end
end
