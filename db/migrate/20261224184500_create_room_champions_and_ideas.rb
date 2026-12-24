# frozen_string_literal: true

# Room champions: members a Room's hosts (or staff) pick each month for
# keeping the Room kind and useful. Room ideas: members suggest a new Room,
# others vote it up, and staff open the ones people want.
class CreateRoomChampionsAndIdeas < ActiveRecord::Migration[8.1]
  def change
    create_table :room_champions do |t|
      t.references :room, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.references :chosen_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.date :month, null: false
      t.string :note, limit: 80
      t.timestamps
    end
    add_index :room_champions, %i[room_id month user_id], unique: true

    create_table :room_ideas do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false, limit: 60
      t.string :description, limit: 240
      t.integer :status, null: false, default: 0
      t.integer :votes_count, null: false, default: 0
      t.references :room, foreign_key: { on_delete: :nullify }
      t.references :decided_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :decided_at
      t.timestamps
    end
    add_index :room_ideas, %i[status votes_count]

    create_table :room_idea_votes do |t|
      t.references :room_idea, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end
    add_index :room_idea_votes, %i[room_idea_id user_id], unique: true
  end
end
