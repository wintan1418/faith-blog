class AddStreamToLiveEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :live_events, :youtube_video_id, :string
    add_column :live_events, :youtube_channel_id, :string
  end
end
