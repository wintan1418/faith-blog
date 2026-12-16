# frozen_string_literal: true

# Each person chooses how their community workspaces look and how large the
# words are (CommunityTheme).
class AddCommunityThemeToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :community_theme, :string, limit: 16, default: "evergreen", null: false
    add_column :users, :community_text_size, :string, limit: 8, default: "standard", null: false
  end
end
