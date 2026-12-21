class AddReelSavesAndCommentThreads < ActiveRecord::Migration[8.1]
  def change
    create_table :reel_saves do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :reel, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :reel_saves, %i[user_id reel_id], unique: true

    create_table :reel_comment_likes do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :reel_comment, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :reel_comment_likes, %i[user_id reel_comment_id], unique: true

    add_reference :reel_comments, :parent, foreign_key: { to_table: :reel_comments, on_delete: :cascade }, index: true
    add_column :reel_comments, :likes_count, :integer, default: 0, null: false
    add_column :reel_comments, :replies_count, :integer, default: 0, null: false
  end
end
