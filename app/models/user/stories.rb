# frozen_string_literal: true

# Statuses (24-hour cards): their own, who saw and reacted, close friends and mutes.
module User::Stories
  extend ActiveSupport::Concern

  included do
    has_many :statuses, dependent: :destroy
    has_many :status_views, foreign_key: :viewer_id, dependent: :delete_all
    has_many :status_reactions, dependent: :delete_all
    has_many :close_friendships, dependent: :delete_all
    has_many :close_friends, through: :close_friendships, source: :friend
    has_many :status_mutes, dependent: :delete_all
  end
end
