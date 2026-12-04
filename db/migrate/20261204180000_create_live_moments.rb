class CreateLiveMoments < ActiveRecord::Migration[8.1]
  def change
    create_table :live_events do |t|
      t.string :title, null: false
      t.string :slug, null: false
      t.string :tagline
      t.text :host_note
      t.datetime :starts_at, null: false
      t.datetime :ends_at, null: false
      t.timestamps
    end
    add_index :live_events, :slug, unique: true
    add_index :live_events, [ :starts_at, :ends_at ]

    create_table :live_updates do |t|
      t.references :live_event, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :body, null: false
      t.string :kind, null: false, default: "update"
      t.boolean :removed, null: false, default: false
      t.datetime :moderated_at
      t.timestamps
    end
    add_index :live_updates, [ :live_event_id, :created_at ]

    create_table :live_checkins do |t|
      t.references :live_event, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :kind, null: false
      t.timestamps
    end
    add_index :live_checkins, [ :live_event_id, :user_id ], unique: true
  end
end
