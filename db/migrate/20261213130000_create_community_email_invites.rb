# frozen_string_literal: true

class CreateCommunityEmailInvites < ActiveRecord::Migration[8.0]
  def change
    create_table :community_email_invites do |t|
      t.references :community, null: false, foreign_key: true
      t.references :inviter, null: false, foreign_key: { to_table: :users }
      t.string :email, null: false
      t.timestamps
      t.index [ :community_id, :email ], unique: true
    end
  end
end
