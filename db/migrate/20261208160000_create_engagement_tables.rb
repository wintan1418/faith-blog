class CreateEngagementTables < ActiveRecord::Migration[8.1]
  def change
    # "We missed you": one row per member per nudge (at most one a week).
    create_table :win_back_nudges do |t|
      t.references :user, null: false, foreign_key: true
      t.date :sent_on, null: false
      t.jsonb :items, null: false, default: []
      t.timestamps
    end
    add_index :win_back_nudges, %i[user_id sent_on], unique: true

    # Friday Night Live: one row per Friday (activity, skip, what went out).
    create_table :friday_nights do |t|
      t.date :night_on, null: false
      t.string :activity, null: false, default: "word_hunt"
      t.boolean :skipped, null: false, default: false
      t.datetime :reminder_sent_at
      t.datetime :live_sent_at
      t.datetime :results_at
      t.bigint :results_post_id
      t.timestamps
    end
    add_index :friday_nights, :night_on, unique: true

    # The daily "Today's leaders" post: one per day.
    create_table :daily_leaderboards do |t|
      t.date :board_on, null: false
      t.bigint :post_id
      t.timestamps
    end
    add_index :daily_leaderboards, :board_on, unique: true
  end
end
