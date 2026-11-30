# frozen_string_literal: true

# Every morning: Brethreign Music posts a few songs and one free music lesson,
# Brethreign Tech shares two hand-picked free courses, and Health, Kitchen and
# Fitness each share one hand-picked guide.
class DailyPicksJob < ApplicationJob
  queue_as :bulk

  def perform(songs: Bots::MusicScout::PER_DAY, lessons: 1, tech: 2, guides: 1)
    music = Bots::MusicScout.call(count: songs)
    learn = Bots::Library.drip("music", count: lessons, at: 30.minutes.ago)
    courses = Bots::Library.drip("tech", count: tech, at: 15.minutes.ago)
    guides = %w[health food fitness].sum { |bot| Bots::Library.drip(bot, count: guides, at: 45.minutes.ago).size }
    Rails.logger.info("[daily picks] #{music.size} songs, #{learn.size} music lessons, #{courses.size} tech courses, #{guides} health, food and fitness guides")
  end
end
