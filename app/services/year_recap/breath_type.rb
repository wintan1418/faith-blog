# frozen_string_literal: true

class YearRecap
  # How someone showed up this year, as one of six types. A description,
  # never a rank: every type is a good one to get.
  #
  #   YearRecap::BreathType.for(stats).name # => "The Gatherer"
  BreathType = Data.define(:key, :name, :line, :icon)

  class BreathType
    TYPES = {
      gatherer: new(key: :gatherer, name: "The Gatherer", icon: "users",
                    line: "You pulled people into the conversation. Your rooms were busy and your replies kept threads alive."),
      intercessor: new(key: :intercessor, name: "The Intercessor", icon: "heart",
                       line: "You stood in the gap for others. When someone asked for prayer, you were there."),
      storyteller: new(key: :storyteller, name: "The Storyteller", icon: "pen",
                       line: "You shared your life in the open, and people found themselves in your words."),
      encourager: new(key: :encourager, name: "The Encourager", icon: "sparkles",
                      line: "You cheered people on. Your reactions told a lot of people they were seen."),
      seeker: new(key: :seeker, name: "The Seeker", icon: "bookopen",
                  line: "You went looking: in the Word, in the games, in the questions."),
      steady_flame: new(key: :steady_flame, name: "The Steady Flame", icon: "flame",
                        line: "You kept showing up, quietly and faithfully, and wrote down what you were thankful for.")
    }.freeze

    # Rough weights so each kind of activity is worth about the same effort.
    SCORES = {
      gatherer: ->(s) { s.messages / 20.0 + s.replies },
      intercessor: ->(s) { s.prayed_for_others * 4.0 },
      storyteller: ->(s) { s.breaths * 1.5 },
      encourager: ->(s) { s.reactions_given / 3.0 },
      seeker: ->(s) { s.bible_days * 4.0 + s.games },
      steady_flame: ->(s) { s.gratitude * 4.0 + s.longest_bible_run * 2.0 }
    }.freeze

    def self.all = TYPES.values

    def self.for(stats)
      key = SCORES.max_by { |_key, score| score.call(stats) }.first
      TYPES.fetch(key)
    end
  end
end
