# frozen_string_literal: true

# One finished day of 21 Days Together (see Together) per member.
class CreateTogetherDays < ActiveRecord::Migration[8.1]
  def change
    create_table :together_days do |t|
      t.references :user, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.integer :year, null: false
      t.integer :day, null: false
      t.string :how, null: false, default: "auto", limit: 10
      t.datetime :done_at, null: false
      t.timestamps
    end
    add_index :together_days, %i[user_id year day], unique: true
    add_index :together_days, %i[year day]
  end
end
