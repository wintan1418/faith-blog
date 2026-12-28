class AddGameAndRoundToQuizDuels < ActiveRecord::Migration[8.1]
  def change
    # Which game the match is (QuizDuel::Games), and the match's own copy of
    # its questions, answers included, so every game plays the same way.
    add_column :quiz_duels, :game, :string, null: false, default: "bible_quiz"
    add_column :quiz_duels, :round, :jsonb, null: false, default: []
  end
end
