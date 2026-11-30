# How "Have you read your Bible today?" shows on the feed: a small bar
# (the default), the full card, or not at all. card_expanded_on remembers
# that a member opened the small bar into the full card for the day.
class AddFeedCardToBibleHabits < ActiveRecord::Migration[8.1]
  def change
    add_column :bible_habits, :feed_card, :string, default: "compact", null: false
    add_column :bible_habits, :card_expanded_on, :date
  end
end
