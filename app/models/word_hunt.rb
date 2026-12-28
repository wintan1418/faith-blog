# frozen_string_literal: true

# The live Word Hunt: one giant grid everyone plays together. A word found
# by anyone is marked for everyone, with the finder's name. When every word
# is found, the next puzzle starts.
#
# A live match (QuizDuel game "word_hunt") has its own small grid instead,
# belonging to the match.
class WordHunt < ApplicationRecord
  has_many :finds, class_name: "WordHuntFind", dependent: :destroy
  belongs_to :quiz_duel, optional: true

  scope :active, -> { where(finished_at: nil) }
  scope :shared, -> { where(quiz_duel_id: nil) }

  # The shared puzzle being played now (makes the first one if there's none).
  def self.current
    active.shared.order(:created_at).last || WordHunt::Generator.create!
  end

  def match? = quiz_duel_id.present?

  def rows = @rows ||= grid.split("\n")
  def letter_at(r, c) = rows.dig(r)&.[](c)
  def word_list = words.map { |w| w["word"] }.sort
  def finished? = finished_at.present?
  def found_words = finds.pluck(:word)

  # Letters on the straight line from one cell to another, or nil if the two
  # cells aren't on a row, column or diagonal.
  def line(from, to)
    r1, c1 = from.map(&:to_i)
    r2, c2 = to.map(&:to_i)
    dr = r2 <=> r1
    dc = c2 <=> c1
    steps = [ (r2 - r1).abs, (c2 - c1).abs ].max
    return nil unless (r2 - r1).abs == (c2 - c1).abs || r1 == r2 || c1 == c2
    return nil unless [ r1, c1, r2, c2 ].all? { |v| v.between?(0, size - 1) }

    cells = (0..steps).map { |i| [ r1 + dr * i, c1 + dc * i ] }
    [ cells.map { |r, c| letter_at(r, c) }.join, cells ]
  end

  # Which listed word (if any) a traced line spells, read either way.
  def word_for(letters)
    list = word_list
    return letters if list.include?(letters)

    reversed = letters.reverse
    reversed if list.include?(reversed)
  end

  def leaderboard(limit: 8)
    finds.group(:user_id).order(Arel.sql("COUNT(*) DESC, MIN(word_hunt_finds.created_at)")).limit(limit).count
         .then { |counts| users = User.where(id: counts.keys).index_by(&:id); counts.map { |id, n| [ users[id], n ] }.select(&:first) }
  end

  def stream_name = "word_hunt_#{id}"
end
