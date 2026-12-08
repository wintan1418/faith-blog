class AddMusicToStatuses < ActiveRecord::Migration[8.1]
  def change
    add_column :statuses, :soundtrack_key, :string
    add_column :statuses, :soundtrack_start, :integer
    add_column :statuses, :song_url, :string
    add_column :statuses, :song_title, :string
    add_column :statuses, :song_artist, :string
  end
end
