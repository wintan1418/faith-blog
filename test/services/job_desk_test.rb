# frozen_string_literal: true

require "test_helper"

# Tech Bro's job desk: practical job-hunting cards, posted in order with a
# flyer each, starting again after the last.
class JobDeskTest < ActiveSupport::TestCase
  test "every card is complete and has its flyer" do
    assert_equal JobDesk.cards.map(&:slug).uniq, JobDesk.cards.map(&:slug)
    assert_equal JobDesk.cards.map(&:title).uniq, JobDesk.cards.map(&:title)
    JobDesk.cards.each do |card|
      assert card.lines.size.between?(4, 6), card.slug
      assert card.tagline.present? && card.body.present? && card.ask.present?, card.slug
      assert card.link.start_with?("/"), card.slug
      assert_includes RemoteWork::STATUSES, card.status, card.slug
      assert Rails.public_path.join(card.flyer_path.delete_prefix("/")).exist?, card.flyer_path
    end
  end

  test "Tech Bro posts one card a day with its flyer, in order, then starts again" do
    create_member("desk_boss", role: :super_admin)
    first = JobDesk.post!
    assert_equal "techbro", first.page.handle
    assert_equal JobDesk.cards.first.title, first.title
    assert first.images.attached?
    assert_includes first.content.to_s, JobDesk.cards.first.ask
    assert_nil JobDesk.post!, "one a day"

    travel_to 1.day.from_now do
      assert_equal JobDesk.cards.second.title, JobDesk.post!.title
    end
    travel_to 2.days.from_now do
      Post.where(id: JobDesk.posts.select(:id)).order(:created_at).last.update_columns(title: JobDesk.cards.last.title)
      assert_equal JobDesk.cards.first.title, JobDesk.post!.title
    end
  end
end
