# frozen_string_literal: true

# Badges and seeds: what a member has earned, and the rank it gives them.
module User::Rewards
  extend ActiveSupport::Concern

  included do
    has_many :user_badges, dependent: :destroy
    has_many :seed_events, dependent: :delete_all
    has_many :seed_rank_ups, dependent: :destroy
  end

  # Seeds: the member's rank comes from their total.
  def seeds_rank = Seeds::Rank.for(seeds_total)

  def seeds_this_week
    seed_events.since(Date.current.beginning_of_week).sum(:points)
  end

  # A rank reached whose celebration hasn't been shown yet.
  def rank_up_pending?
    seeds_rank_reached.to_i > seeds_rank_seen.to_i
  end
end
