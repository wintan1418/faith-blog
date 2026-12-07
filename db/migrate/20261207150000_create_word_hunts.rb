# frozen_string_literal: true

# Word Hunt: one giant shared word-search grid. Words found by anyone stay
# found, for everyone, with the finder's name.
class CreateWordHunts < ActiveRecord::Migration[8.1]
  def change
    create_table :word_hunts do |t|
      t.string :title, null: false
      t.integer :size, null: false
      t.text :grid, null: false # rows joined by newlines
      t.jsonb :words, null: false, default: [] # [{ "word", "r", "c", "dr", "dc" }]
      t.datetime :finished_at
      t.timestamps
    end

    create_table :word_hunt_finds do |t|
      t.references :word_hunt, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :word, null: false
      t.jsonb :cells, null: false, default: []
      t.timestamps
    end
    add_index :word_hunt_finds, %i[word_hunt_id word], unique: true
  end
end
