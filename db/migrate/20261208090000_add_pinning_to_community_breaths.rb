# frozen_string_literal: true

# Community starter kit: the owner can pin posts (the welcome post starts
# pinned), and the welcome post is marked so the first-week checklist can
# tell it apart from real updates.
class AddPinningToCommunityBreaths < ActiveRecord::Migration[8.1]
  def change
    add_column :community_breaths, :pinned_at, :datetime
    add_column :community_breaths, :welcome, :boolean, default: false, null: false
  end
end
