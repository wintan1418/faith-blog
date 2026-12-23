# frozen_string_literal: true

# Brethren Card v2: four layouts, eleven film palettes (the old four colours
# map onto their nearest palette), church/assembly optional, and card stats
# (views, contact saves, QR scans).
class BrethrenCardV2 < ActiveRecord::Migration[8.1]
  LEGACY = { "mint" => "evergreen", "midnight" => "ocean", "gold" => "desert", "light" => "silver" }.freeze

  def up
    add_column :profiles, :card_layout, :string, limit: 20, null: false, default: "film"
    add_column :profiles, :card_show_assembly, :boolean, null: false, default: true
    change_column_default :profiles, :card_style, from: "mint", to: "evergreen"
    LEGACY.each { |old, new| execute "UPDATE profiles SET card_style = '#{new}' WHERE card_style = '#{old}'" }

    create_table :card_events do |t|
      t.references :owner, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.references :viewer, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :guest_key, limit: 64
      t.integer :kind, null: false
      t.date :happened_on, null: false
      t.timestamps
    end
    add_index :card_events, [ :owner_id, :kind, :viewer_id, :happened_on ], unique: true, where: "viewer_id IS NOT NULL", name: "index_card_events_member_once_a_day"
    add_index :card_events, [ :owner_id, :kind, :guest_key, :happened_on ], unique: true, where: "guest_key IS NOT NULL", name: "index_card_events_guest_once_a_day"
    add_index :card_events, [ :owner_id, :happened_on ]
  end

  def down
    drop_table :card_events
    LEGACY.each { |old, new| execute "UPDATE profiles SET card_style = '#{old}' WHERE card_style = '#{new}'" }
    execute "UPDATE profiles SET card_style = 'mint' WHERE card_style NOT IN ('mint', 'midnight', 'gold', 'light')"
    change_column_default :profiles, :card_style, from: "evergreen", to: "mint"
    remove_column :profiles, :card_show_assembly
    remove_column :profiles, :card_layout
  end
end
