# frozen_string_literal: true

# "Make your feed yours": the categories a member picked for their main feed
# (FeedCategories keys). Empty means everything, which is how every member starts.
class AddFeedCategoriesToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :feed_categories, :string, array: true, default: [], null: false
  end
end
