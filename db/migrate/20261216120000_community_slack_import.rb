# frozen_string_literal: true

# Slack history can be brought into a community, threads included: messages
# say where they came from, and thread replies keep their author's name too.
class CommunitySlackImport < ActiveRecord::Migration[8.1]
  def up
    add_column :community_breaths, :imported_from, :string
    add_column :community_replies, :imported_name, :string
    execute "UPDATE community_breaths SET imported_from = 'whatsapp' WHERE imported_name IS NOT NULL"
  end

  def down
    remove_column :community_replies, :imported_name
    remove_column :community_breaths, :imported_from
  end
end
