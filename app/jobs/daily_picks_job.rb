# frozen_string_literal: true

# Every morning: Brethreign Music posts a few songs and one free music lesson,
# and Brethreign Tech shares two hand-picked free courses.
class DailyPicksJob < ApplicationJob
  queue_as :bulk

  def perform(songs: Bots::MusicScout::PER_DAY, lessons: 1, tech: 2)
    music = Bots::MusicScout.call(count: songs)
    learn = Bots::Library.drip("music", count: lessons, at: 30.minutes.ago)
    courses = Bots::Library.drip("tech", count: tech, at: 15.minutes.ago)
    Rails.logger.info("[daily picks] #{music.size} songs, #{learn.size} music lessons, #{courses.size} tech courses")
  end
end
