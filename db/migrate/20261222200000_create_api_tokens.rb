# frozen_string_literal: true

# Personal API tokens: let a member post to Brethreign from other tools
# (GoHighLevel, Zapier, Make, their own scripts). Only a SHA-256 digest of the
# token is stored; the token itself is shown once, when it's made.
class CreateApiTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :api_tokens do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :page, foreign_key: { on_delete: :nullify }
      t.string :name, null: false
      t.string :token_digest, null: false
      t.string :token_hint, null: false # the last 4 characters, to tell tokens apart in the list
      t.string :scopes, null: false, default: "posts:write"
      t.datetime :last_used_at
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :api_tokens, :token_digest, unique: true
  end
end
