# frozen_string_literal: true

# The daily "Today's leaders" post (see DailyBoard).
class DailyBoardJob < ApplicationJob
  queue_as :default

  def perform
    post = DailyBoard.post!
    Rails.logger.info("[daily board] #{post ? "posted ##{post.id}" : 'nothing to post'}")
  end
end
