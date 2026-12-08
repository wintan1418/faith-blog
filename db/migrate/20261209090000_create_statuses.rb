class CreateStatuses < ActiveRecord::Migration[8.1]
  def change
    create_table :statuses do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.integer :kind, null: false, default: 0
      t.text :body
      t.string :background
      t.string :font
      t.string :card
      t.integer :audience, null: false, default: 0
      t.references :community, foreign_key: true, index: true
      t.datetime :expires_at, null: false
      t.datetime :removed_at
      t.bigint :removed_by_id
      t.integer :moderation_status, null: false, default: 0
      t.datetime :moderated_at
      t.integer :image_width
      t.integer :image_height
      t.text :placeholder
      t.integer :views_count, null: false, default: 0
      t.integer :reactions_count, null: false, default: 0
      t.timestamps
    end
    add_index :statuses, [ :user_id, :expires_at ]
    add_index :statuses, :expires_at

    create_table :status_views do |t|
      t.references :status, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :viewer, null: false, foreign_key: { to_table: :users, on_delete: :cascade }, index: true
      t.datetime :created_at, null: false
    end
    add_index :status_views, [ :status_id, :viewer_id ], unique: true

    create_table :status_reactions do |t|
      t.references :status, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: true
      t.string :kind, null: false
      t.timestamps
    end
    add_index :status_reactions, [ :status_id, :user_id ], unique: true

    create_table :close_friendships do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :friend, null: false, foreign_key: { to_table: :users, on_delete: :cascade }, index: true
      t.datetime :created_at, null: false
    end
    add_index :close_friendships, [ :user_id, :friend_id ], unique: true

    create_table :status_mutes do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :muted, null: false, foreign_key: { to_table: :users, on_delete: :cascade }, index: true
      t.datetime :created_at, null: false
    end
    add_index :status_mutes, [ :user_id, :muted_id ], unique: true

    add_column :users, :status_replies_allowed, :boolean, null: false, default: true
  end
end
