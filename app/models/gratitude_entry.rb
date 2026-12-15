# frozen_string_literal: true

# One day of #31DaysOfGrateful (see Gratitude). Saving one also posts it to
# the feed as a breath, which goes through moderation like any other.
class GratitudeEntry < ApplicationRecord
  belongs_to :user
  belongs_to :post, optional: true

  validates :body, presence: true, length: { maximum: 280 }
  validates :day, inclusion: { in: 1..Gratitude::DAYS }
  validates :day, uniqueness: { scope: %i[user_id year], message: "is already filled in" }
  validate :not_in_the_future, on: :create

  before_validation { self.body = body.to_s.squish }

  # Entries whose breath is live (published and passed moderation).
  scope :visible, -> { joins(:post).merge(Post.published) }
  scope :newest, -> { order(created_at: :desc) }
  # The ids of the breaths that carry a day of thanks: the main feed leaves
  # these out and shows them together in one card (see FeedController).
  def self.post_ids = where.not(post_id: nil).select(:post_id)

  def self.post!(user:, day:, body:, year: Gratitude.year)
    transaction do
      entry = create!(user: user, day: day, body: body, year: year)
      post = Post.create!(user: user, kind: :breath, status: :published,
                          content: ERB::Util.html_escape(Gratitude.breath_text(entry.day, entry.body)).gsub("\n", "<br>"))
      entry.update!(post: post)
      entry
    end.tap { |entry| ShareCardJob.perform_later(entry.post_id) }
  end

  private

  def not_in_the_future
    errors.add(:day, "hasn't come yet") if year == Gratitude.year && day.to_i > Gratitude.day_today
  end
end
