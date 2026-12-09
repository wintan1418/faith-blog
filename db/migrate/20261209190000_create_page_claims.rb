# frozen_string_literal: true

# A page Brethreign prepared for a church, ministry or organisation, waiting
# for its leader to claim it through a private link (/claim/<token>).
class CreatePageClaims < ActiveRecord::Migration[8.1]
  def change
    create_table :page_claims do |t|
      t.references :page, null: false, foreign_key: { on_delete: :cascade }
      t.references :prepared_by, null: false, foreign_key: { to_table: :users }
      t.references :claimed_by, foreign_key: { to_table: :users }
      t.string :token, null: false
      t.string :leader_name, limit: 120
      t.boolean :keep_helper, null: false, default: true
      t.datetime :expires_at, null: false
      t.datetime :opened_at
      t.datetime :claimed_at
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :page_claims, :token, unique: true
  end
end
