# frozen_string_literal: true

class CommunityPrayerAmen < ApplicationRecord
  # The inflector reads "amen" as an already-plural "…men" word and derives
  # the table as "community_prayer_amen": pin the real name.
  self.table_name = "community_prayer_amens"

  belongs_to :community_prayer, counter_cache: :amens_count
  belongs_to :user

  validates :user_id, uniqueness: { scope: :community_prayer_id }
end
