# frozen_string_literal: true

# What a community needs to work as a full team chat: unread tracking and
# alert settings per member, admins and moderators, announcement-only and
# private channels, edited posts, events with RSVPs, polls and saved posts.
class CompleteCommunityChat < ActiveRecord::Migration[8.1]
  def change
    change_table :community_memberships, bulk: true do |t|
      t.datetime :last_read_at
      t.jsonb :channel_reads, null: false, default: {}
      t.integer :notify, null: false, default: 0
      t.jsonb :muted_channel_ids, null: false, default: []
    end

    change_table :community_channels, bulk: true do |t|
      t.integer :posting, null: false, default: 0
      t.boolean :private, null: false, default: false
    end

    create_table :community_channel_members do |t|
      t.references :community_channel, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
      t.index %i[community_channel_id user_id], unique: true, name: "index_community_channel_members_once"
    end

    add_column :community_breaths, :edited_at, :datetime
    add_column :community_replies, :edited_at, :datetime

    create_table :community_events do |t|
      t.references :community, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :title, null: false
      t.text :details
      t.string :location
      t.datetime :starts_at, null: false
      t.datetime :ends_at
      t.datetime :reminded_at
      t.timestamps
      t.index %i[community_id starts_at]
    end

    create_table :community_event_rsvps do |t|
      t.references :community_event, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.integer :answer, null: false, default: 0
      t.timestamps
      t.index %i[community_event_id user_id], unique: true, name: "index_community_event_rsvps_once"
    end

    create_table :community_polls do |t|
      t.references :community_breath, null: false, foreign_key: true, index: { unique: true }
      t.datetime :closes_at
      t.timestamps
    end

    create_table :community_poll_options do |t|
      t.references :community_poll, null: false, foreign_key: true
      t.string :text, null: false
      t.integer :position, null: false, default: 0
      t.integer :votes_count, null: false, default: 0
      t.timestamps
    end

    create_table :community_poll_votes do |t|
      t.references :community_poll, null: false, foreign_key: true
      t.references :community_poll_option, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
      t.index %i[community_poll_id user_id], unique: true, name: "index_community_poll_votes_once"
    end

    create_table :community_saves do |t|
      t.references :community_breath, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
      t.index %i[community_breath_id user_id], unique: true, name: "index_community_saves_once"
    end
  end
end
