# frozen_string_literal: true

# Who viewed your profile: one row per viewer per profile per day (guests by
# a hashed visitor key), with where they found you and, for the stats, the
# viewer's city and field as they were that day.
class CreateProfileViews < ActiveRecord::Migration[8.1]
  def change
    create_table :profile_views do |t|
      t.references :viewed, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.references :viewer, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :guest_key, limit: 64
      t.date :viewed_on, null: false
      t.string :source, null: false, default: "other", limit: 20
      t.boolean :anonymous, null: false, default: false
      t.string :viewer_city, limit: 120
      t.string :viewer_field, limit: 120
      t.string :viewer_company, limit: 160
      t.timestamps
    end
    add_index :profile_views, [ :viewed_id, :viewer_id, :viewed_on ], unique: true, where: "viewer_id IS NOT NULL", name: "index_profile_views_once_a_day"
    add_index :profile_views, [ :viewed_id, :guest_key, :viewed_on ], unique: true, where: "guest_key IS NOT NULL", name: "index_profile_views_guest_once_a_day"
    add_index :profile_views, [ :viewed_id, :viewed_on ]

    # After 90 days the rows go; the count per day stays here.
    create_table :profile_view_totals do |t|
      t.references :viewed, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.date :viewed_on, null: false
      t.integer :views_count, null: false, default: 0
    end
    add_index :profile_view_totals, [ :viewed_id, :viewed_on ], unique: true

    # The Monday "people viewed your profile this week" alert.
    create_table :profile_view_weeks do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.date :week_start, null: false
      t.integer :views_count, null: false, default: 0
      t.string :top_city, limit: 120
      t.integer :top_city_count, null: false, default: 0
      t.timestamps
    end
    add_index :profile_view_weeks, [ :user_id, :week_start ], unique: true

    add_column :profiles, :browse_privately, :boolean, null: false, default: false
  end
end
