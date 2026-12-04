class CreateLiveViewers < ActiveRecord::Migration[8.1]
  def change
    create_table :live_viewers do |t|
      t.references :live_event, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :token, null: false
      t.datetime :seen_at, null: false
    end
    add_index :live_viewers, [ :live_event_id, :token ], unique: true
    add_index :live_viewers, [ :live_event_id, :seen_at ]
  end
end
