class AddLeftByToQuizDuels < ActiveRecord::Migration[8.1]
  def change
    # The player who stopped answering, when the other claimed the match.
    add_reference :quiz_duels, :left_by, foreign_key: { to_table: :users, on_delete: :nullify }
  end
end
