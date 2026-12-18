class CreateAmbassadorApplications < ActiveRecord::Migration[8.1]
  def change
    create_table :ambassador_applications do |t|
      t.references :user, foreign_key: { on_delete: :nullify }, null: true
      t.string :name, null: false, limit: 120
      t.string :email, null: false, limit: 255
      t.string :phone, limit: 40
      t.string :country, null: false, limit: 2
      t.string :city, limit: 120
      t.string :reach, array: true, null: false, default: []
      t.text :message
      t.string :source, limit: 60
      t.integer :status, null: false, default: 0
      t.timestamps
    end
    add_index :ambassador_applications, :country
    add_index :ambassador_applications, :created_at
  end
end
