# frozen_string_literal: true

# Quiet hours: pushes and emails that arrive between quiet_hours_start and
# quiet_hours_end (the member's local hours) wait and go out as one morning
# summary. notifications.quiet_held marks what is waiting (1 push, 2 email).
class AddQuietHours < ActiveRecord::Migration[8.1]
  def change
    change_table :users, bulk: true do |t|
      t.boolean :quiet_hours_enabled, default: true, null: false
      t.integer :quiet_hours_start, limit: 2, default: 22, null: false
      t.integer :quiet_hours_end, limit: 2, default: 7, null: false
    end
    add_column :notifications, :quiet_held, :integer, limit: 2, default: 0, null: false
    add_index :notifications, :user_id, where: "quiet_held > 0", name: "index_notifications_quiet_held"
  end
end
