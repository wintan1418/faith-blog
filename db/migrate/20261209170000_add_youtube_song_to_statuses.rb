class AddYoutubeSongToStatuses < ActiveRecord::Migration[8.1]
  def change
    add_column :statuses, :song_youtube_id, :string
    add_column :statuses, :song_start, :integer
  end
end
