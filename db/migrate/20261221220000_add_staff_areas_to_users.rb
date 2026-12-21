class AddStaffAreasToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :staff_areas, :string, array: true, default: [], null: false
  end
end
