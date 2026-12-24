# frozen_string_literal: true

# A Room going live: its hosts (or staff) open a live hour, with a title and
# an optional call link. While it runs the Room glows and a "Join live" pill
# shows above the feed. Joins count who came.
class CreateRoomLiveSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :room_live_sessions do |t|
      t.references :room, null: false, foreign_key: true
      t.references :started_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :title, null: false, limit: 80
      t.string :link, limit: 500
      t.datetime :ends_at, null: false
      t.integer :joins_count, null: false, default: 0
      t.timestamps
    end
    add_index :room_live_sessions, :ends_at

    create_table :room_live_joins do |t|
      t.references :room_live_session, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end
    add_index :room_live_joins, %i[room_live_session_id user_id], unique: true
  end
end
