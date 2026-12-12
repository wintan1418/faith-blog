class AddMilestoneToPosts < ActiveRecord::Migration[8.1]
  def change
    add_column :posts, :milestone, :jsonb
  end
end
