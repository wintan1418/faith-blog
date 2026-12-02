# frozen_string_literal: true

# Tech Bro pathways: which stages of which pathway a member has finished.
class CreatePathwayProgresses < ActiveRecord::Migration[8.1]
  def change
    create_table :pathway_progresses do |t|
      t.references :user, null: false, foreign_key: true
      t.string :pathway, null: false
      t.integer :stage, null: false
      t.timestamps
    end
    add_index :pathway_progresses, %i[user_id pathway stage], unique: true
  end
end
