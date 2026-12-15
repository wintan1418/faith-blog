# frozen_string_literal: true

# What sets communities apart from a group chat: must-read announcements
# with who has seen them, groups inside a community, a public page with
# requests to join, event check-in and sign-up lists, imported chat
# history, and what the leader's weekly pulse needs to know.
class CommunityEdge < ActiveRecord::Migration[8.1]
  def change
    change_table :community_breaths, bulk: true do |t|
      t.datetime :must_read_at
      t.string :imported_name
    end
    add_index :community_breaths, [ :community_id, :must_read_at ], where: "must_read_at IS NOT NULL"

    create_table :community_acks do |t|
      t.references :community_breath, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.datetime :created_at, null: false
    end
    add_index :community_acks, [ :community_breath_id, :user_id ], unique: true

    change_table :communities, bulk: true do |t|
      t.references :parent, foreign_key: { to_table: :communities }
      t.boolean :public_page, null: false, default: false
      t.string :meeting_times
      t.string :location
      t.string :accent, null: false, default: "mint"
    end

    change_table :community_memberships, bulk: true do |t|
      t.datetime :introduced_at
      t.datetime :last_seen_at
    end

    create_table :community_join_requests do |t|
      t.references :community, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :note
      t.timestamps
    end
    add_index :community_join_requests, [ :community_id, :user_id ], unique: true

    add_column :community_event_rsvps, :checked_in_at, :datetime

    create_table :community_event_slots do |t|
      t.references :community_event, null: false, foreign_key: true
      t.references :user, foreign_key: true
      t.string :label, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
  end
end
