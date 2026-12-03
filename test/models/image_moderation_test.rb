# frozen_string_literal: true

require "test_helper"

# Pictures get the same AI look as text. (The offline test moderator flags by file name.)
class ImageModerationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  PNG = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")

  def image(name) = { io: StringIO.new(PNG), filename: name, content_type: "image/png" }

  def make_user(name)
    create_member(name)
  end

  def photo_message(name = "photo.png")
    conversation = Conversation.find_or_create_between!(@sender, @recipient)
    message = conversation.messages.new(sender: @sender)
    message.images.attach(image(name))
    message
  end

  def unreadable_storage(&)
    ImageModeration.stub(:payload, ->(*, **) { raise ImageModeration::Unreadable, "storage down" }, &)
  end

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @sender = make_user("pic_sender")
    @recipient = make_user("pic_recipient")
  end

  test "an explicit photo in a post makes the gate block it" do
    room = Room.create!(name: "Pic Room", description: "x", room_type: :general, is_public: true)
    post = Post.new(user: @sender, room: room, title: "Sunset", content: "God's creation", status: :published)
    post.images.attach(image("nsfw.png"))
    post.save! # the gate runs after saving, once the photo is uploaded

    verdict = Ai::Moderation::PostGatekeeper.call(post: post)
    assert verdict.block?
    assert_includes verdict.categories, "explicit_adult"
  end

  test "an ordinary photo in a post is fine" do
    room = Room.create!(name: "Pic Room 2", description: "x", room_type: :general, is_public: true)
    post = Post.new(user: @sender, room: room, title: "Sunset", content: "God's creation", status: :published)
    post.images.attach(image("sunset.png"))
    post.save!

    assert Ai::Moderation::PostGatekeeper.call(post: post).allow?
  end

  test "a photo-only message with an explicit picture is removed and not notified" do
    conversation = Conversation.find_or_create_between!(@sender, @recipient)
    message = conversation.messages.new(sender: @sender)
    message.images.attach(image("nsfw.png"))
    message.save!

    assert message.reload.removed?
    assert_equal 0, @recipient.notifications.direct_message.count
  end

  test "an explicit profile photo is taken down and the person is told" do
    @sender.profile.avatar.attach(image("nsfw.png"))
    @sender.profile.save!

    assert_not @sender.profile.reload.avatar.attached?
    assert_equal 1, @sender.notifications.content_removed.count
  end

  test "an ordinary profile photo stays" do
    @sender.profile.avatar.attach(image("me.png"))
    @sender.profile.save!

    assert @sender.profile.reload.avatar.attached?
  end
  test "moderation looks at every picture a post may carry" do
    assert_operator ImageModeration::MAX_IMAGES, :>=, Post::MAX_IMAGES
    assert_operator ImageModeration::MAX_IMAGES, :>=, Message::MAX_IMAGES
    assert_operator ImageModeration::MAX_IMAGES, :>=, PortfolioItem::MAX_IMAGES

    room = Room.create!(name: "Pic Room 5", description: "x", room_type: :general, is_public: true)
    post = Post.new(user: @sender, room: room, title: "Five photos", content: "God's creation", status: :published)
    (1..(Post::MAX_IMAGES - 1)).each { |i| post.images.attach(image("sunset#{i}.png")) }
    post.images.attach(image("nsfw.png")) # the last allowed picture
    post.save!
    assert_equal Post::MAX_IMAGES, post.images.count

    verdict = Ai::Moderation::PostGatekeeper.call(post: post)
    assert verdict.block?, "the #{Post::MAX_IMAGES}th picture must be checked too"
  end

  test "strict review raises when a picture can't be read; lenient review skips it" do
    blob = ActiveStorage::Blob.create_and_upload!(**image("x.png"))
    def blob.download = raise(Errno::ECONNRESET)

    assert_raises(ImageModeration::Unreadable) { ImageModeration.review([ blob ], kind: "message", strict: true) }
    assert_nil ImageModeration.review([ blob ], kind: "message")
  end

  test "a photo message whose picture can't be read is retried, not delivered as safe" do
    message = photo_message
    assert_enqueued_with(job: MessageModerationJob) do
      unreadable_storage { message.save! }
    end

    message.reload
    assert_nil message.moderated_at
    assert_not message.removed?
    assert_equal 0, @recipient.notifications.direct_message.count
  end

  test "after the retries run out a photo message fails open, logged and reported" do
    message = nil
    unreadable_storage { (message = photo_message).save! }
    clear_enqueued_jobs

    job = MessageModerationJob.new(message)
    spent = MessageModerationJob::IMAGE_READ_ATTEMPTS - 1
    job.executions = spent
    job.exception_executions = { [ ImageModeration::Unreadable ].to_s => spent }
    assert_error_reported(ImageModeration::Unreadable) do
      assert_no_enqueued_jobs(only: MessageModerationJob) do
        unreadable_storage { job.perform_now }
      end
    end

    assert_not message.reload.removed?
    assert_equal 1, @recipient.notifications.direct_message.count
  end

  test "a retried photo message is checked once storage is back" do
    message = photo_message("nsfw.png")
    unreadable_storage { message.save! }
    assert_not message.reload.removed?

    perform_enqueued_jobs(only: MessageModerationJob)
    assert message.reload.removed?
    assert_equal 0, @recipient.notifications.direct_message.count
  end

  test "a text-only message is unaffected" do
    conversation = Conversation.find_or_create_between!(@sender, @recipient)
    unreadable_storage { conversation.messages.create!(sender: @sender, body: "Peace be with you") }
    assert_equal 1, @recipient.notifications.direct_message.count
    assert_no_enqueued_jobs(only: MessageModerationJob)
  end
end
