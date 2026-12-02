class CreateTestimonials < ActiveRecord::Migration[8.1]
  def change
    create_table :testimonials do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.text :body, null: false
      t.string :byline, limit: 80
      t.integer :status, null: false, default: 0
      t.datetime :approved_at
      t.boolean :featured, null: false, default: false
      t.timestamps
    end
    add_index :testimonials, [ :status, :featured, :approved_at ]
  end
end
