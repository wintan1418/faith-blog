# frozen_string_literal: true

# Builds a Word Hunt: picks words from the bank, places them in any of the
# eight directions (overlaps allowed when the letters agree), and fills the
# rest with random letters.
class WordHunt::Generator
  SIZE = 30
  WORD_COUNT = 40

  BANK = %w[
    GENESIS EXODUS LEVITICUS NUMBERS JOSHUA JUDGES RUTH SAMUEL KINGS EZRA NEHEMIAH ESTHER JOB PSALMS PROVERBS
    ISAIAH JEREMIAH EZEKIEL DANIEL HOSEA JOEL AMOS JONAH MICAH NAHUM HABAKKUK HAGGAI MALACHI MATTHEW MARK LUKE
    JOHN ACTS ROMANS GALATIANS EPHESIANS COLOSSIANS TIMOTHY TITUS HEBREWS JAMES PETER JUDE REVELATION
    ABRAHAM SARAH ISAAC REBEKAH JACOB RACHEL JOSEPH MOSES AARON MIRIAM DEBORAH GIDEON SAMSON HANNAH DAVID
    SOLOMON ELIJAH ELISHA NAOMI BOAZ MARY MARTHA LAZARUS ZACCHAEUS PAUL SILAS BARNABAS LYDIA PRISCILLA STEPHEN
    GRACE MERCY FAITH HOPE LOVE PEACE JOY PATIENCE KINDNESS GOODNESS GENTLENESS TRUTH WISDOM PRAYER PRAISE
    WORSHIP SALVATION REDEEMER SHEPHERD MESSIAH EMMANUEL CROSS ALTAR MANNA COVENANT KINGDOM GLORY HALLELUJAH
    BETHLEHEM NAZARETH JERUSALEM GALILEE JORDAN EDEN ZION ARK
  ].freeze

  DIRECTIONS = [ [ 0, 1 ], [ 1, 0 ], [ 1, 1 ], [ -1, 1 ], [ 0, -1 ], [ -1, 0 ], [ -1, -1 ], [ 1, -1 ] ].freeze

  def self.create!(size: SIZE, count: WORD_COUNT, title: nil, random: Random.new)
    new(size: size, count: count, random: random).build.then do |grid, placed|
      WordHunt.create!(title: title || "Word Hunt ##{WordHunt.count + 1}", size: size,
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
    BANK.shuffle(random: @random).each do |word|
      break if placed.size >= @count
      next if word.length > @size

      spot = place(grid, word)
      placed << spot if spot
    end
    letters = ("A".."Z").to_a
    grid.each { |row| row.map! { |ch| ch || letters.sample(random: @random) } }
    [ grid, placed ]
  end

  private

  def place(grid, word)
    200.times do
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
