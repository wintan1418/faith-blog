# frozen_string_literal: true

# The writing bots, each on its own schedule (config/recurring.yml):
# "briefing" (Brethreign Briefing, morning and evening), "sports" (Sports
# Roundup), "words" (Wordsmith), "careers" (Career Compass), "fixes" (the next Fix Log entry) and
# "book:<slug>" (the next chapter of a Book Club book).
class BotWriterJob < ApplicationJob
  queue_as :bulk

  def perform(kind)
    post = case kind.to_s
    when "briefing" then Bots::Digest.post!(:briefing)
    when "sports" then Bots::Digest.post!(:sports)
    when "words" then Wordsmith.post!
    when "careers" then CareerCompass.post!
    when "techbro" then TechBro.post!
    when "fixes" then FixLog.post!
    when /\Abook:(.+)\z/ then BookClub.post_next!(Regexp.last_match(1))
    end
    Rails.logger.info("[bot writer] #{kind}: #{post ? "posted ##{post.id}" : 'nothing to post'}")
  end
end
