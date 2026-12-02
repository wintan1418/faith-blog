# frozen_string_literal: true

# What members say about Brethreign, in their own words. A member writes one
# (and can edit it); staff approve it before it can appear on the homepage.
# Editing an approved one sends it back for review.
class Testimonial < ApplicationRecord
  BODY_RANGE = 20..320
  HOMEPAGE_MINIMUM = 3 # the homepage wall only shows once there are this many

  belongs_to :user

  enum :status, { pending: 0, approved: 1, hidden: 2 }, default: :pending

  normalizes :body, with: ->(b) { b.to_s.squish }
  normalizes :byline, with: ->(b) { b.to_s.squish.presence }

  validates :body, length: { in: BODY_RANGE, message: "should be between #{BODY_RANGE.min} and #{BODY_RANGE.max} characters" }
  validates :byline, length: { maximum: 80 }

  before_save :back_to_review, if: -> { approved? && will_save_change_to_body? && !will_save_change_to_status? }

  scope :wall, -> { approved.joins(:user).merge(User.active).order(featured: :desc, approved_at: :desc) }

  def self.for_homepage(limit: 24)
    list = wall.includes(user: { profile: { avatar_attachment: :blob } }).limit(limit).to_a
    list.size >= HOMEPAGE_MINIMUM ? list : []
  end

  def approve!(featured: self.featured) = update!(status: :approved, approved_at: approved_at || Time.current, featured: featured)

  def suggested_byline
    user.profile&.headline.presence
  end

  private

  def back_to_review
    self.status = :pending
  end
end
