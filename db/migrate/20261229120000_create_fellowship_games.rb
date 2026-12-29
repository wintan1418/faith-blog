# frozen_string_literal: true

# Fellowship: two members read three passages together, answer one question
# each, then see what the other saw (see FellowshipGame).
class CreateFellowshipGames < ActiveRecord::Migration[8.1]
  def change
    create_table :fellowship_games do |t|
      t.references :host, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.references :guest, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :invitee, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :left_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.integer :status, null: false, default: 0
      t.string :theme, null: false, limit: 30
      t.string :passage_ids, array: true, null: false, default: []
      t.integer :round_index, null: false, default: 0
      # One hash per round: who said Amen, who has read, the answers and
      # when each was locked in, reactions, who is ready for the next one,
      # and the shared Listen start.
      t.jsonb :rounds, null: false, default: []
      # { user_id => prayer request } and the ids of members who prayed.
      t.jsonb :prayers, null: false, default: {}
      t.bigint :prayed_ids, array: true, null: false, default: []
      # { user_id => last time their page checked in }
      t.jsonb :seen, null: false, default: {}
      # { passage_id => the read-aloud audio for it, from BiblioRata }
      t.jsonb :audio, null: false, default: {}
      t.bigint :rematch_id
      t.datetime :expires_at, null: false
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
    end
    add_index :fellowship_games, %i[status expires_at]
  end
end
