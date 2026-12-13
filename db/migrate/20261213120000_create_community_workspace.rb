# frozen_string_literal: true

# A community can now work like a team space: channels inside the stream,
# a weekly check-in, and an asks-and-offers board.
class CreateCommunityWorkspace < ActiveRecord::Migration[8.0]
  def change
    create_table :community_channels do |t|
      t.references :community, null: false, foreign_key: true
      t.string :name, null: false
      t.string :slug, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
      t.index [ :community_id, :slug ], unique: true
    end
    add_reference :community_breaths, :channel, foreign_key: { to_table: :community_channels, on_delete: :nullify }

    create_table :community_checkins do |t|
      t.references :community, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.date :week_on, null: false
      t.string :goal, null: false, limit: 280
      t.string :outcome, limit: 500
      t.integer :status, null: false, default: 0
      t.timestamps
      t.index [ :community_id, :user_id, :week_on ], unique: true, name: "index_community_checkins_one_per_week"
    end

    create_table :community_asks do |t|
      t.references :community, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.integer :kind, null: false, default: 0
      t.string :title, null: false, limit: 120
      t.string :details, limit: 1000
      t.datetime :closed_at
      t.timestamps
      t.index [ :community_id, :closed_at ]
    end
  end
end
