# Calm motion is the default; members who enjoy the bouncier glass bar can
# switch "Lively motion" on in Settings, Appearance.
class AddLivelyMotionToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :lively_motion, :boolean, default: false, null: false
  end
end
