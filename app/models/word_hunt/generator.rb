# frozen_string_literal: true

# Builds a Word Hunt: picks words from the bank, places them in any of the
# eight directions (overlaps allowed when the letters agree), and fills the
# rest with random letters.
class WordHunt::Generator
  # The Grand Word Hunt: every word in the bank, in one giant grid.
  SIZE = 110
  WORD_COUNT = 2_000 # i.e. all of them

  # { "WORD" => "Group" }, from config/word_hunt_words.yml (KJV spellings).
  def self.bank
    @bank ||= YAML.load_file(Rails.root.join("config/word_hunt_words.yml")).each_with_object({}) do |(group, words), all|
      words.each { |w| all[w.to_s] ||= group }
    end.freeze
  end

  DIRECTIONS = [ [ 0, 1 ], [ 1, 0 ], [ 1, 1 ], [ -1, 1 ], [ 0, -1 ], [ -1, 0 ], [ -1, -1 ], [ 1, -1 ] ].freeze

  # A live match's grid (QuizDuel game "word_hunt"): small, few words, and
  # words of 4 to 8 letters picked at random rather than the longest ones.
  MATCH_SIZE = 12
  MATCH_WORDS = 10
  MATCH_LENGTHS = 4..8

  def self.create!(size: SIZE, count: WORD_COUNT, title: nil, random: Random.new, lengths: nil, quiz_duel: nil)
    new(size: size, count: count, random: random, lengths: lengths).build.then do |grid, placed|
      WordHunt.create!(title: title || "Grand Word Hunt ##{WordHunt.count + 1}", size: size,
                       grid: grid.map(&:join).join("\n"), words: placed, quiz_duel: quiz_duel)
    end
  end

  def self.create_for_match!(duel, random: Random.new)
    create!(size: MATCH_SIZE, count: MATCH_WORDS, lengths: MATCH_LENGTHS, random: random,
            title: "Word Hunt match", quiz_duel: duel)
  end

  def initialize(size:, count:, random:, lengths: nil)
    @size = size
    @count = count
    @random = random
    @lengths = lengths
  end

  def build
    grid = Array.new(@size) { Array.new(@size) }
    placed = []
    # Longest first: they're hardest to fit, so they go in while there's room.
    candidates.sort_by { |w| -w.length }.each do |word|
      break if placed.size >= @count
      next if word.length > @size

      spot = place(grid, word)
      placed << spot.merge("group" => self.class.bank[word]) if spot
    end
    letters = ("A".."Z").to_a
    grid.each { |row| row.map! { |ch| ch || letters.sample(random: @random) } }
    [ grid, placed ]
  end

  private

  # Every word in the bank, or for a match a random handful of the right
  # lengths (spares, in case some don't fit).
  def candidates
    words = self.class.bank.keys.shuffle(random: @random)
    return words unless @lengths

    words.select { |w| @lengths.cover?(w.length) }.first(@count * 3)
  end

  def place(grid, word)
    400.times do
      dr, dc = DIRECTIONS.sample(random: @random)
      r = @random.rand(@size)
      c = @random.rand(@size)
      cells = word.length.times.map { |i| [ r + dr * i, c + dc * i ] }
      next unless cells.all? { |rr, cc| rr.between?(0, @size - 1) && cc.between?(0, @size - 1) }
      next unless cells.each_with_index.all? { |(rr, cc), i| grid[rr][cc].nil? || grid[rr][cc] == word[i] }

      cells.each_with_index { |(rr, cc), i| grid[rr][cc] = word[i] }
      return { "word" => word, "r" => r, "c" => c, "dr" => dr, "dc" => dc }
    end
    nil
  end
end
