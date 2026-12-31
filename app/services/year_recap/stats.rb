# frozen_string_literal: true

class YearRecap
  # A member's counted year, frozen so it can be cached (YearRecap#stats).
  class Stats < Data.define(:breaths, :first_breath, :reactions, :reacted_by, :reactions_given,
                            :prayer_requests, :answered, :prayers_received, :prayed_by, :prayer_countries,
                            :prayed_for_others, :replies, :messages, :gratitude, :bible_days,
                            :longest_bible_run, :games, :seeds, :rank)
    FIELDS = members - [ :first_breath ]

    def still_praying = prayer_requests - answered
  end
end
