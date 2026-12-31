# frozen_string_literal: true

# A breath can carry a video (a processed Reel, super admins only), and a
# scheduled breath can open early on each member's own clock: release_on is
# the local date it appears from, wherever they are (New Year at midnight).
class AddVideoAndLocalReleaseToPosts < ActiveRecord::Migration[8.1]
  def change
    add_reference :posts, :reel, foreign_key: { on_delete: :nullify }, null: true
    add_column :posts, :release_on, :date
    add_index :posts, :release_on, where: "release_on IS NOT NULL"
  end
end
