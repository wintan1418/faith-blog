# frozen_string_literal: true

# Admin → Outreach: the founder's "bring your community to Brethreign" emails,
# one organisation at a time, with a tracked start link and an opt-out list.
class CreateOutreachInvites < ActiveRecord::Migration[8.1]
  def change
    create_table :outreach_invites do |t|
      t.string :organisation_name, null: false
      t.string :contact_name
      t.string :email, null: false
      t.integer :kind, null: false, default: 0
      t.string :subject, null: false
      t.text :body, null: false
      t.integer :status, null: false, default: 0
      t.string :token, null: false
      t.references :sent_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :community, foreign_key: { on_delete: :nullify }
      t.datetime :sent_at
      t.datetime :clicked_at
      t.string :failure
      t.timestamps
    end
    add_index :outreach_invites, :token, unique: true
    add_index :outreach_invites, "lower(email)", name: "index_outreach_invites_on_lower_email"

    create_table :outreach_opt_outs do |t|
      t.string :email, null: false
      t.references :outreach_invite, foreign_key: { on_delete: :nullify }
      t.timestamps
    end
    add_index :outreach_opt_outs, "lower(email)", unique: true, name: "index_outreach_opt_outs_on_lower_email"
  end
end
