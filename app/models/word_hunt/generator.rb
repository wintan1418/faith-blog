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

  def self.create!(size: SIZE, count: WORD_COUNT, title: nil, random: Random.new)
    new(size: size, count: count, random: random).build.then do |grid, placed|
      WordHunt.create!(title: title || "Grand Word Hunt ##{WordHunt.count + 1}", size: size,
                       grid: grid.map(&:join).join("\n"), words: placed)
    end
  end

  def initialize(size:, count:, random:)
    @size = size
    @count = count
    @random = random
  end

  def build
    grid = Array.new(@size) { Array.new(@size) }
    placed = []
    # Longest first: they're hardest to fit, so they go in while there's room.
    self.class.bank.keys.shuffle(random: @random).sort_by { |w| -w.length }.each do |word|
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
