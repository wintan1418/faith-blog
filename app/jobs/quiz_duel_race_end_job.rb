# frozen_string_literal: true

# Ends a race match (Word Hunt) when its time is up, even if both players
# have closed the page.
class QuizDuelRaceEndJob < ApplicationJob
  queue_as :default

  def perform(duel)
    duel.finish_race!
  end
end
