# frozen_string_literal: true

# The writing bots, each on its own schedule (config/recurring.yml):
# "briefing" (Brethreign Briefing, morning and evening), "sports" (Sports
# Roundup) and "words" (Wordsmith).
class BotWriterJob < ApplicationJob
  queue_as :bulk

  def perform(kind)
    post = case kind.to_s
    when "briefing" then Bots::Digest.post!(:briefing)
    when "sports" then Bots::Digest.post!(:sports)
    when "words" then Wordsmith.post!
    end
    Rails.logger.info("[bot writer] #{kind}: #{post ? "posted ##{post.id}" : 'nothing to post'}")
  end
end
