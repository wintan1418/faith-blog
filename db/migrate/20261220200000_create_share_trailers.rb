# frozen_string_literal: true

# Short AI-written teasers for sharing a breath elsewhere (WhatsApp or
# Snapchat status, X, stories): "Write a trailer" in the share menu. Each row
# is one try; members get ShareTrailer::FREE_TRIES per breath.
class CreateShareTrailers < ActiveRecord::Migration[8.0]
  def change
    create_table :share_trailers do |t|
      t.references :post, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.text :body, null: false
      t.string :model
      t.timestamps
    end
    add_index :share_trailers, [ :user_id, :post_id ]
  end
end
