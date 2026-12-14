# frozen_string_literal: true

# The writing bots, each on its own schedule (config/recurring.yml):
# "briefing" (Brethreign Briefing, morning and evening), "sports" (Sports
# Roundup), "words" (Wordsmith), "careers" (Career Compass), "remotework" (Tech Bro's remote AI work guides), "jobdesk" (his job desk cards), "fixes" (the next Fix Log entry),
# "didyouknow", "style", "travel", "events" (Around the World), "docs" (Documentary Club), "daily" (the Brethreign Daily flyer) and
# "book:<slug>" (the next chapter of a Book Club book).
class BotWriterJob < ApplicationJob
  queue_as :ai

  def perform(kind)
    post = case kind.to_s
    when "briefing" then Bots::Digest.post!(:briefing)
    when "sports" then Bots::Digest.post!(:sports)
    when "words" then Wordsmith.post!
    when "careers" then CareerCompass.post!
    when "techbro" then TechBro.post!
    when "remotework" then RemoteWorkPosts.post!
    when "jobdesk" then JobDesk.post!
    when "fixes" then FixLog.post!
    when "didyouknow" then DidYouKnow.post!
    when "style" then StyleNotes.post!
    when "travel" then Wanderlist.post!
    when "events" then AroundTheWorld.post!
    when "docs" then DocumentaryClub.post!
    when "daily" then BrethreignDaily.post!
    when /\Abook:(.+)\z/ then BookClub.post_next!(Regexp.last_match(1))
    end
    Rails.logger.info("[bot writer] #{kind}: #{post ? "posted ##{post.id}" : 'nothing to post'}")
  end
end
