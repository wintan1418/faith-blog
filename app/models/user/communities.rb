# frozen_string_literal: true

# Communities a member belongs to or owns, and what they do inside them.
module User::Communities
  extend ActiveSupport::Concern

  included do
    has_many :community_memberships, dependent: :destroy
    has_many :communities, through: :community_memberships
    has_many :owned_communities, class_name: "Community", foreign_key: :owner_id, dependent: :destroy
    has_many :community_breaths, dependent: :destroy
    has_many :community_events, dependent: :destroy
    has_many :community_event_rsvps, dependent: :destroy
    has_many :community_poll_votes, dependent: :destroy
    has_many :community_saves, class_name: "CommunitySave", dependent: :destroy
    has_many :community_channel_members, dependent: :destroy
    has_many :community_prayers, dependent: :destroy
    has_many :community_prayer_amens, dependent: :destroy
  end
end
