# frozen_string_literal: true

require "test_helper"

class StatusPurgeJobTest < ActiveJob::TestCase
  test "deletes statuses a week after they expire, keeps the rest" do
    author = create_member("purge_author")
    old = author.statuses.create!(kind: :text, body: "Old", background: "mint")
    recent = author.statuses.create!(kind: :text, body: "Recent", background: "mint")
    old.update_columns(expires_at: 8.days.ago)
    recent.update_columns(expires_at: 2.days.ago)

    StatusPurgeJob.perform_now
    refute Status.exists?(old.id)
    assert Status.exists?(recent.id)
  end
end
