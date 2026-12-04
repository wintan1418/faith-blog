class CreateBrotherlyUses < ActiveRecord::Migration[8.1]
  # Brotherly (the composer's writing helper): how many times each member
  # used it on each day (Lagos), for the 5-a-day allowance.
  def change
    create_table :brotherly_uses do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.date :day, null: false
      t.integer :uses, null: false, default: 0
      t.timestamps
    end
    add_index :brotherly_uses, [ :user_id, :day ], unique: true
  end
end
