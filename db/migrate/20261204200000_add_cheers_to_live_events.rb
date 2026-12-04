class AddCheersToLiveEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :live_events, :cheers_count, :integer, null: false, default: 0
  end
end
