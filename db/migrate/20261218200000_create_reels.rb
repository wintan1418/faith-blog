class CreateReels < ActiveRecord::Migration[8.1]
  def change
    create_table :reels do |t|
      t.references :user, null: false, foreign_key: true
      t.string :caption, limit: 300
      t.integer :state, null: false, default: 0
      t.integer :moderation_status, null: false, default: 0
      t.integer :duration_ms
      t.integer :width
      t.integer :height
      t.boolean :sample, null: false, default: false
      t.integer :likes_count, null: false, default: 0
      t.integer :views_count, null: false, default: 0
      t.string :failure_reason
      t.datetime :removed_at
      t.timestamps
    end
    add_index :reels, [ :state, :moderation_status, :created_at ]

    create_table :reel_likes do |t|
      t.references :reel, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end
    add_index :reel_likes, [ :reel_id, :user_id ], unique: true
  end
end
