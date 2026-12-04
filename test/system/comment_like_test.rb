# frozen_string_literal: true

require "application_system_test_case"

# Members couldn't like a comment from the feed: the thread that opens under a
# breath had no reactions at all. Brotherly was also missing from every
# comment and reply box. Both now work in the feed thread and on the page.
class CommentLikeTest < ApplicationSystemTestCase
  include Warden::Test::Helpers
  include ActionView::RecordIdentifier

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @member = create_member("cl_member", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                         tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    author = create_member("cl_author")
    room = Room.create!(name: "CL Room", description: "x", room_type: :general, is_public: true)
    @post = Post.create!(user: author, room: room, title: "Rejoice always", content: "Grace and peace " * 20,
                         status: :published, moderation_status: :approved, allow_comments: true)
    @comment = @post.comments.create!(user: author, content: "Amen to this word", moderation_status: :approved)
    login_as @member, scope: :user
  end

  teardown { Warden.test_reset! }

  def bro_reply(text)
    { "content" => [ { "type" => "text", "text" => { text: text, changes: [], tips: [], note: "Nicely said." }.to_json } ] }
  end

  def open_feed_thread
    visit feed_path
    find("##{dom_id(@post)} button[aria-label='Comment']").click
    assert_selector "##{dom_id(@post, :thread)} ##{dom_id(@comment)}"
  end

  test "liking a comment in the feed thread, then taking it back" do
    open_feed_thread
    reactions = "##{dom_id(@comment, :reactions)}"
    within(reactions) { find(".fc-reaction-add", text: "Amen").click }
    assert_selector "#{reactions} .fc-reaction-pill.is-mine", text: "1"
    assert_equal "🙏", @member.likes.find_by(likeable: @comment)&.reaction_emoji
    # Still in the thread, not navigated away.
    assert_selector "##{dom_id(@post, :thread)} ##{dom_id(@comment)}"

    find("#{reactions} .fc-reaction-pill.is-mine").click
    assert_no_selector "#{reactions} .fc-reaction-pill.is-mine"
    assert_nil @member.likes.find_by(likeable: @comment)
  end

  test "liking a comment on the breath's page" do
    visit post_path(@post)
    within("##{dom_id(@comment, :reactions)}") { find(".fc-reaction-add", text: "Amen").click }
    assert_selector "##{dom_id(@comment, :reactions)} .fc-reaction-pill.is-mine"
    assert_equal "🙏", @member.likes.find_by(likeable: @comment)&.reaction_emoji
  end

  test "Brotherly tidies a reply in the feed thread" do
    open_feed_thread
    form = "##{dom_id(@post, :inline_form)}"
    find("#{form} textarea").fill_in(with: "i thank god for this comunity")
    Ai::Moderation::Client.stub(:call, ->(**) { bro_reply("I thank God for this community.") }) do
      find("#{form} .fc-brotherly-btn").click
      find("#{form} .eg-bro-mode[data-mode='fix']").click
      assert_selector "#{form} .eg-bro-text", text: "I thank God for this community."
    end
    find("#{form} .eg-bro-use").click
    assert_equal "I thank God for this community.", find("#{form} textarea").value
    assert_selector "#{form} .eg-bro", text: "it's in your reply"
  end

  test "Brotherly in a nested reply box in the feed thread" do
    open_feed_thread
    within("##{dom_id(@comment)}") { find(".fc-inline-comment-replybtn").click }
    box = "##{dom_id(@comment)} .fc-inline-comment-replyform"
    find("#{box} textarea").fill_in(with: "amen brother well said today")
    Ai::Moderation::Client.stub(:call, ->(**) { bro_reply("Amen, brother. Well said today.") }) do
      find("#{box} .fc-brotherly-btn").click
      find("#{box} .eg-bro-mode[data-mode='fix']").click
      assert_selector "#{box} .eg-bro-text", text: "Amen, brother. Well said today."
    end
    find("#{box} .eg-bro-use").click
    assert_equal "Amen, brother. Well said today.", find("#{box} textarea").value
  end

  test "Brotherly in the page's comment box, which keeps its design after posting" do
    visit post_path(@post)
    find(".composer-collapsed").click
    find("#comment_form trix-editor").set("so blessed by this post")
    Ai::Moderation::Client.stub(:call, ->(**) { bro_reply("So blessed by this post.") }) do
      find("#comment_form .fc-brotherly-btn").click
      find("#comment_form .eg-bro-mode[data-mode='polish']").click
      assert_selector "#comment_form .eg-bro-text", text: "So blessed by this post."
    end
    find("#comment_form .eg-bro-use").click
    assert_selector "#comment_form trix-editor", text: "So blessed by this post."

    find("#comment_form input[type=submit][value='Post']").click
    assert_selector ".cm-body, .fc-social-text", text: "So blessed by this post."
    # The swapped-in box is the same design, with Brotherly.
    assert_selector "#comment_form.composer-form .fc-brotherly-btn", visible: :all
  end
end
