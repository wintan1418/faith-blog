# frozen_string_literal: true

# A poll on a community post: the post's text is the question, each member
# picks one option and may change their mind until the poll is closed.
class CommunityPoll < ApplicationRecord
  MIN_OPTIONS = 2
  MAX_OPTIONS = 6

  belongs_to :breath, class_name: "CommunityBreath", foreign_key: :community_breath_id, inverse_of: :poll
  has_many :options, -> { order(:position, :id) }, class_name: "CommunityPollOption", dependent: :destroy, inverse_of: :poll
  has_many :votes, class_name: "CommunityPollVote", dependent: :destroy

  validate :enough_options

  delegate :community, to: :breath

  def closed? = closes_at.present? && closes_at <= Time.current
  def total_votes = options.sum(&:votes_count)
  def choice_of(user) = votes.find { |v| v.user_id == user&.id }&.community_poll_option_id

  # Picks the option, moves the vote from another, or takes it back when the
  # same option is picked twice.
  def vote!(user, option)
    raise ActiveRecord::RecordInvalid, self if closed?

    transaction do
      existing = votes.find_by(user: user)
      same = existing&.community_poll_option_id == option.id
      existing&.destroy!
      votes.create!(user: user, option: option) unless same
    end
    community.announce_change(community_breath_id, "react")
  end

  private

  def enough_options
    count = options.reject(&:marked_for_destruction?).size
    errors.add(:base, "A poll needs between #{MIN_OPTIONS} and #{MAX_OPTIONS} options.") unless count.between?(MIN_OPTIONS, MAX_OPTIONS)
  end
end
