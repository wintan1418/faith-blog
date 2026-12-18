class CreateReelComments < ActiveRecord::Migration[8.1]
  def change
    create_table :reel_comments do |t|
      t.references :reel, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :body, limit: 500, null: false
      t.datetime :removed_at
      t.timestamps
    end
    add_index :reel_comments, %i[reel_id created_at]
    add_column :reels, :comments_count, :integer, null: false, default: 0
  end
end
