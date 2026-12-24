# frozen_string_literal: true

# Brethren Packs: lists of people any member can make and share, so a
# newcomer can follow everyone in one tap (BrethrenPack).
class CreateBrethrenPacks < ActiveRecord::Migration[8.1]
  def change
    create_table :brethren_packs do |t|
      t.references :user, null: false, foreign_key: true
      t.string :title, null: false
      t.text :description
      t.string :slug, null: false
      t.datetime :featured_at
      t.integer :members_count, null: false, default: 0
      t.timestamps
    end
    add_index :brethren_packs, :slug, unique: true
    add_index :brethren_packs, :featured_at

    create_table :brethren_pack_members do |t|
      t.references :brethren_pack, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :brethren_pack_members, %i[brethren_pack_id user_id], unique: true
  end
end
