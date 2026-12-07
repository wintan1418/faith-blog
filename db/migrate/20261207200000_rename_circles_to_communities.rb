# frozen_string_literal: true

# Prayer Circles grow into Communities: a church, workplace, campus, family,
# friends or any group, joined by invite link (brethreign.com/c/<code>).
# Tables, keys and indexes are renamed so the code and the screens use one
# word; polymorphic type names follow. Existing circles become communities of
# kind "prayer".
class RenameCirclesToCommunities < ActiveRecord::Migration[8.1]
  CLASS_RENAMES = {
    "Circle" => "Community", "CircleMembership" => "CommunityMembership", "CircleBreath" => "CommunityBreath",
    "CirclePrayer" => "CommunityPrayer", "CirclePrayerAmen" => "CommunityPrayerAmen"
  }.freeze

  def up
    rename_table :circles, :communities
    rename_table :circle_memberships, :community_memberships
    rename_table :circle_breaths, :community_breaths
    rename_table :circle_prayers, :community_prayers
    rename_table :circle_prayer_amens, :community_prayer_amens

    rename_column :community_memberships, :circle_id, :community_id
    rename_column :community_breaths, :circle_id, :community_id
    rename_column :community_prayers, :circle_id, :community_id
    rename_column :community_prayer_amens, :circle_prayer_id, :community_prayer_id

    add_column :communities, :kind, :integer, default: 0, null: false
    execute "UPDATE communities SET kind = 6" # the ones so far were prayer circles

    swap_polymorphic_types(CLASS_RENAMES)
  end

  def down
    swap_polymorphic_types(CLASS_RENAMES.invert)
    remove_column :communities, :kind

    rename_column :community_prayer_amens, :community_prayer_id, :circle_prayer_id
    rename_column :community_prayers, :community_id, :circle_id
    rename_column :community_breaths, :community_id, :circle_id
    rename_column :community_memberships, :community_id, :circle_id

    rename_table :community_prayer_amens, :circle_prayer_amens
    rename_table :community_prayers, :circle_prayers
    rename_table :community_breaths, :circle_breaths
    rename_table :community_memberships, :circle_memberships
    rename_table :communities, :circles
  end

  private

  # Notifications, reports, seeds and the like point at records by class name.
  def swap_polymorphic_types(map)
    connection.tables.each do |table|
      connection.columns(table).each do |col|
        next unless col.name.end_with?("_type") && col.type == :string

        map.each do |from, to|
          execute "UPDATE #{quote_table_name(table)} SET #{quote_column_name(col.name)} = #{quote(to)} " \
                  "WHERE #{quote_column_name(col.name)} = #{quote(from)}"
        end
      end
    end
  end
end
