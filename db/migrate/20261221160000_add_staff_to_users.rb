class AddStaffToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :staff, :boolean, default: false, null: false
    add_column :users, :staff_title, :string, limit: 40
  end
end
