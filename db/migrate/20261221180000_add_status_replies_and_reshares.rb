# Status replies carry the status they answer (a WhatsApp-style quote card in
# the chat), statuses remember whose status they reshare, and members choose
# whether their statuses may be reshared.
class AddStatusRepliesAndReshares < ActiveRecord::Migration[8.1]
  def change
    add_reference :messages, :status, foreign_key: { on_delete: :nullify }, index: true
    add_column :messages, :status_quote, :jsonb
    add_reference :statuses, :reshared_from, foreign_key: { to_table: :users, on_delete: :nullify }, index: true
    add_column :users, :status_reshares_allowed, :boolean, default: true, null: false
  end
end
