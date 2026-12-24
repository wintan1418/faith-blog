# frozen_string_literal: true

# Local time: the member's IANA time zone (reported by their device), whether
# we keep it up to date automatically, and who may see their local time.
class AddLocalTimeToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :time_zone, :string, limit: 64
    add_column :users, :time_zone_auto, :boolean, default: true, null: false
    add_column :users, :local_time_visibility, :integer, default: 0, null: false
  end
end
