# A Word Hunt match (QuizDuel game "word_hunt") gets its own small grid.
# Shared hunts have no duel.
class AddQuizDuelToWordHunts < ActiveRecord::Migration[8.1]
  def change
    add_reference :word_hunts, :quiz_duel, index: { unique: true }, foreign_key: { on_delete: :cascade }
  end
end
