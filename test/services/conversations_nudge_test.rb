# frozen_string_literal: true

require "test_helper"

class ConversationsNudgeTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    Rails.cache.clear
    @founder = create_member("wintan", role: :admin)
    @ada = create_member("cn_ada")
    @ben = create_member("cn_ben")
    @cara = create_member("cn_cara")
    @quiet = create_member("cn_quiet")
    User.where(id: [ @ada, @ben, @cara, @quiet ].map(&:id)).update_all(created_at: 30.days.ago)

    @lively = breath(@ada, "What helped you most when you started a new job?")
    reply(@lively, @ben)
    reply(@lively, @cara)
    @one_reply = breath(@ben, "Morning all")
    reply(@one_reply, @cara)
  end

  def breath(user, text, **attrs)
    Post.create!(user: user, kind: :breath, status: :published, published_at: 1.day.ago, content: text, **attrs)
  end

  def reply(post, user) = Comment.create!(post: post, user: user, content: "Good one")

  test "the week's conversations: replied to by two or more people, one per author" do
    second = breath(@ada, "Another from Ada")
    reply(second, @ben)
    reply(second, @cara)

    posts = ConversationsThisWeek.for(@quiet)
    assert_equal 1, posts.size, "one reply isn't a conversation yet, and Ada shows once"
    assert_includes [ @lively, second ], posts.first
  end

  test "it leaves out the viewer's own breaths, old ones and anonymous ones" do
    assert_empty ConversationsThisWeek.for(@ada)

    @lively.update_columns(published_at: 10.days.ago)
    Rails.cache.clear
    assert_empty ConversationsThisWeek.for(@quiet)

    @lively.update_columns(published_at: 1.day.ago, anonymous: true)
    Rails.cache.clear
    assert_empty ConversationsThisWeek.for(@quiet)
  end

  test "it leaves out people the viewer blocked" do
    MessageBlock.create!(blocker: @quiet, blocked: @ada)
    assert_empty ConversationsThisWeek.for(@quiet.reload)
  end

  test "gone quiet: no replies and at most one breath in two weeks, and not brand new" do
    quiet = ConversationsNudge.gone_quiet.to_a
    assert_includes quiet, @quiet
    assert_includes quiet, @ada, "one breath and no replies still counts as quiet"
    assert_not_includes quiet, @ben, "Ben replied"
    assert_not_includes quiet, @founder

    newcomer = create_member("cn_new")
    assert_not_includes ConversationsNudge.gone_quiet.to_a, newcomer
  end

  test "the message names the conversations with links, and goes once a week" do
    assert_no_emails do
      assert_operator ConversationsNudge.deliver!(users: User.where(id: @quiet.id)), :==, 1
    end
    message = Conversation.between(@founder, @quiet).messages.last
    assert_includes message.body, "Hi cn_quiet"
    assert_includes message.body, "@cn_ada"
    assert_includes message.body, "/posts/#{@lively.to_param}"
    assert_includes message.body, ConversationsNudge::SETTINGS_URL
    assert message.quiet?, "it pushes but sends no email"

    assert_not_includes ConversationsNudge.quiet_members.to_a, @quiet.reload
    assert_includes ConversationsNudge.quiet_members(7.days.from_now).to_a, @quiet
  end

  test "nothing is sent when there are no conversations, or when they switched it off" do
    Comment.delete_all
    Rails.cache.clear
    assert_equal 0, ConversationsNudge.deliver!(users: User.where(id: @quiet.id))

    @quiet.dismiss_card!(ConversationsNudge::OPT_OUT_KEY)
    assert_not_includes ConversationsNudge.quiet_members.to_a, @quiet
  end

  test "the weekly digest shows a quiet member the conversations to join" do
    @quiet.update!(email_notifications_enabled: true)
    mail = WeeklyDigestMailer.with(user: @quiet).weekly_digest
    assert_equal "A conversation worth joining on Brethreign this week", mail.subject
    assert_includes mail.text_part.body.to_s, "Conversations worth joining this week"
    assert_includes mail.text_part.body.to_s, "What helped you most"

    mail = WeeklyDigestMailer.with(user: @ben).weekly_digest
    assert_no_match(/worth joining/, mail.subject)
  end
end
