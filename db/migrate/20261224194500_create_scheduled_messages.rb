# frozen_string_literal: true

# Send later: a chat message written now and delivered at send_at (usually
# the other person's morning). Text only for now.
class CreateScheduledMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :scheduled_messages do |t|
      t.references :conversation, null: false, foreign_key: true
      t.references :sender, null: false, foreign_key: { to_table: :users }
      t.text :body, null: false
      t.datetime :send_at, null: false
      t.integer :status, null: false, default: 0
      t.references :message, foreign_key: { on_delete: :nullify }
      t.string :failure_reason
      t.datetime :sent_at
      t.timestamps
    end
    add_index :scheduled_messages, :send_at, where: "status = 0", name: "index_scheduled_messages_due"
    add_index :scheduled_messages, [ :sender_id, :status ]
  end
end
