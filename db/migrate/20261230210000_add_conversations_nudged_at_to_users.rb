# frozen_string_literal: true

# When a member last got the weekly "conversations to join" inbox message
# (ConversationsNudge), so nobody gets it more than once a week.
class AddConversationsNudgedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :conversations_nudged_at, :datetime
  end
end
