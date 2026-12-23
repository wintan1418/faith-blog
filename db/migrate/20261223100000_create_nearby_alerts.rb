# frozen_string_literal: true

# People near you: every "just joined" and Sunday roundup alert sent, so a
# person is never suggested twice and the weekly caps can be kept.
class CreateNearbyAlerts < ActiveRecord::Migration[8.1]
  def change
    create_table :nearby_alerts do |t|
      t.references :user, null: false, foreign_key: true # who got the alert
      t.references :subject, foreign_key: { to_table: :users, on_delete: :cascade } # who joined (none for a roundup)
      t.string :kind, null: false, default: "joined"
      t.integer :people_count, null: false, default: 1
      t.string :city_name
      t.string :field
      t.integer :mutuals_count, null: false, default: 0
      t.timestamps
    end
    add_index :nearby_alerts, [ :user_id, :subject_id ], unique: true, where: "subject_id IS NOT NULL"
    add_index :nearby_alerts, [ :user_id, :created_at ]
  end
end
