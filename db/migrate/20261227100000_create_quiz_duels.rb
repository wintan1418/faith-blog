class CreateQuizDuels < ActiveRecord::Migration[8.1]
  def change
    create_table :quiz_duels do |t|
      t.references :host, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.references :guest, foreign_key: { to_table: :users, on_delete: :nullify }
      # Set for a rematch or a direct challenge: only this member may join.
      t.references :invitee, foreign_key: { to_table: :users, on_delete: :nullify }
      t.integer :status, null: false, default: 0
      t.string :theme
      t.string :difficulty
      t.bigint :question_ids, array: true, null: false, default: []
      t.jsonb :answers, null: false, default: []
      t.integer :turn_index, null: false, default: 0
      t.integer :host_score, null: false, default: 0
      t.integer :guest_score, null: false, default: 0
      t.references :winner, foreign_key: { to_table: :users, on_delete: :nullify }
      t.bigint :rematch_id
      t.datetime :turn_started_at
      t.datetime :expires_at, null: false
      t.datetime :finished_at
      t.timestamps
    end
    add_index :quiz_duels, [ :status, :expires_at ]
  end
end
