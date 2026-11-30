# Lets members keep email notifications on but stop an email for every chat message.
class AddEmailMessagesEnabledToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :email_messages_enabled, :boolean, default: true, null: false
  end
end
