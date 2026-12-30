# frozen_string_literal: true

# Each of these single-column indexes is the leading column of a full
# (non-partial) composite index on the same table, so Postgres can use the
# composite for every query the single one served (foreign keys included).
# Dropping them saves disk and write work on busy tables.
#
#   follows.follower_id   -> [follower_id, following_id] (unique)
#   posts.user_id         -> [user_id, status]
#   posts.room_id         -> [room_id, status, published_at]
#   reshares.user_id      -> [user_id, created_at]
#   notifications.user_id -> [user_id, created_at]
class RemoveRedundantSingleColumnIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  INDEXES = [
    [ :follows, :follower_id, "index_follows_on_follower_id" ],
    [ :posts, :user_id, "index_posts_on_user_id" ],
    [ :posts, :room_id, "index_posts_on_room_id" ],
    [ :reshares, :user_id, "index_reshares_on_user_id" ],
    [ :notifications, :user_id, "index_notifications_on_user_id" ]
  ].freeze

  def up
    INDEXES.each do |table, column, name|
      remove_index table, column, name: name, if_exists: true, algorithm: :concurrently
    end
  end

  def down
    INDEXES.each do |table, column, name|
      add_index table, column, name: name, if_not_exists: true, algorithm: :concurrently
    end
  end
end
