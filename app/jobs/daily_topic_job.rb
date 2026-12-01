# frozen_string_literal: true

# Every morning at 10 (Lagos): the official Brethreign page asks the topic of
# the day (see DailyTopic).
class DailyTopicJob < ApplicationJob
  queue_as :default

  def perform
    post = DailyTopic.post!
    Rails.logger.info("[daily topic] #{post ? "posted ##{post.id}" : 'nothing to post'}")
  end
end
