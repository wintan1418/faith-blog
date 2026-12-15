# frozen_string_literal: true

# Communities work like a team chat: a post has a thread of replies, and
# posts and replies carry emoji reactions (several per person, as in Slack).
# Pictures on a post use Active Storage and need no table of their own.
class AddThreadsAndReactionsToCommunities < ActiveRecord::Migration[8.0]
  def change
    create_table :community_replies do |t|
      t.references :community_breath, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.text :body, null: false
      t.timestamps
    end

    create_table :community_reactions do |t|
      t.references :reactable, polymorphic: true, null: false
      t.references :user, null: false, foreign_key: true
      t.string :emoji, null: false, limit: 16
      t.timestamps
    end
    add_index :community_reactions, %i[reactable_type reactable_id user_id emoji], unique: true, name: "index_community_reactions_once_each"

    add_column :community_breaths, :replies_count, :integer, null: false, default: 0
  end
end
