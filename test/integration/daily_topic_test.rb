# frozen_string_literal: true

require "test_helper"

# Topic of the day: the official Brethreign page asks one short question a
# day, in order, skipping seasonal ones out of season, never twice a day.
class DailyTopicTest < ActiveSupport::TestCase
  setup do
    @owner = create_member("brethreign_owner")
    @page = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    @page.memberships.find_or_initialize_by(user: @owner).update!(role: :owner, status: :active, accepted_at: Time.current)
  end

  test "posts the first topic from the official page, once a day" do
    travel_to Time.zone.local(2026, 12, 2, 10) do
      post = DailyTopic.post!
      assert_equal @page, post.page
      assert post.published?
      assert_includes post.content.to_plain_text, DailyTopic.topics.first[:text]
      assert_includes post.tag_list, "topic of the day"
      assert_nil DailyTopic.post!, "only one a day"
    end
  end

  test "goes in order day by day, and skips Christmas topics outside December" do
    travel_to(Time.zone.local(2026, 12, 2, 10)) { DailyTopic.post! }
    travel_to Time.zone.local(2026, 12, 3, 10) do
      assert_includes DailyTopic.post!.content.to_plain_text, "Christmas tradition"
    end
    travel_to Time.zone.local(2027, 2, 3, 10) do
      text = DailyTopic.post!.content.to_plain_text
      assert_not_includes text, "Christmas"
      assert_includes text, DailyTopic.topics[2][:text]
    end
  end

  test "the job runs it" do
    travel_to Time.zone.local(2026, 12, 2, 10) do
      assert_difference -> { Post.where(page: @page).count }, 1 do
        DailyTopicJob.perform_now
      end
    end
  end
end
