class AddReelToMessages < ActiveRecord::Migration[8.1]
  def change
    add_reference :messages, :reel, foreign_key: { on_delete: :nullify }, null: true
  end
end
