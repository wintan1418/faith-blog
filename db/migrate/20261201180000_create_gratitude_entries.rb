# frozen_string_literal: true

# #31DaysOfGrateful: one thing a member is grateful for, each day of December.
class CreateGratitudeEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :gratitude_entries do |t|
      t.references :user, null: false, foreign_key: true
      t.references :post, foreign_key: { on_delete: :nullify }
      t.integer :year, null: false
      t.integer :day, null: false
      t.string :body, null: false, limit: 280
      t.timestamps
    end
    add_index :gratitude_entries, %i[user_id year day], unique: true
    add_index :gratitude_entries, %i[year day created_at]
  end
end
