# frozen_string_literal: true

# Gifts sent outside the card checkout (Venmo, bank transfer): a giver reports
# one ("I've sent it"), an admin confirms it when it lands, and confirmed gifts
# count towards the public progress on /give. Admins can also record one.
class CreateGivingGifts < ActiveRecord::Migration[8.0]
  def change
    create_table :giving_gifts do |t|
      t.integer :amount_minor, null: false
      t.string :currency, limit: 3, null: false, default: "USD"
      t.integer :usd_cents # its value in US dollars, set on confirming
      t.string :via, limit: 16, null: false, default: "other"
      t.string :status, limit: 16, null: false, default: "reported"
      t.integer :phase, null: false, default: 1
      t.string :name, limit: 80
      t.string :email
      t.text :message
      t.boolean :show_name, null: false, default: false
      t.date :received_on
      t.datetime :confirmed_at
      t.references :user, foreign_key: { on_delete: :nullify }
      t.references :recorded_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :giving_gifts, [ :status, :phase ]
  end
end
