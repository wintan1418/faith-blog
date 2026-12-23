# frozen_string_literal: true

# "catch_up" (a day or more away, from WinBack's 24 hour tier) or "missed"
# (the longer "We missed you" gap).
class AddTierToWinBackNudges < ActiveRecord::Migration[8.1]
  def change
    add_column :win_back_nudges, :tier, :string, default: "missed", null: false
  end
end
