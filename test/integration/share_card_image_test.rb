# frozen_string_literal: true

require "test_helper"

# Season breaths show their card in the feed: a #31DaysOfGrateful thanks
# gets the gratitude card, an Advent "how it went" breath the door card.
class ShareCardImageTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup { @me = create_member("card_maker") }

  def size_of(attachment)
    img = Vips::Image.new_from_buffer(attachment.download, "")
    [ img.width, img.height ]
  end

  test "a gratitude thanks gets its card" do
    travel_to Time.zone.local(2026, 12, 3, 12) do
      perform_enqueued_jobs do
        GratitudeEntry.post!(user: @me, day: 2, body: "rain after a dry season")
        entry = GratitudeEntry.post!(user: @me, day: 3, body: "my church family")
        post = entry.post.reload
        assert_equal 1, post.images.count
        assert_equal [ 1080, 1350 ], size_of(post.images.first)
      end
    end
  end

  test "an Advent how-it-went breath gets the door card; other breaths don't" do
    perform_enqueued_jobs do
      advent = Post.create!(user: @me, kind: :breath, status: :published, content: "Advent door 2: Pray for a friend by name, then tell them you did.<br><br>It felt good.")
      plain = Post.create!(user: @me, kind: :breath, status: :published, content: "Just a normal breath about advent doors")
      assert_equal 1, advent.reload.images.count
      assert_equal [ 1080, 1350 ], size_of(advent.images.first)
      assert_equal 0, plain.reload.images.count
    end
  end

  test "breaths that already have pictures are left alone" do
    post = Post.create!(user: @me, kind: :breath, status: :published, content: "Advent door 1: done!")
    post.images.attach(io: StringIO.new(ShareCardImage.advent(day: 1, verse: "v", reference: "r", act: "a")), filename: "mine.jpg", content_type: "image/jpeg")
    ShareCardJob.perform_now(post.id)
    assert_equal 1, post.reload.images.count
  end
end
