# frozen_string_literal: true

class Reshare < ApplicationRecord
  belongs_to :user
  belongs_to :post, counter_cache: :reshares_count

  validates :user_id, uniqueness: { scope: :post_id, message: "has already reshared this post" }
  validates :thought, length: { maximum: 280 }, allow_blank: true
  validate :cannot_reshare_own_post

  after_create :create_notification

  def with_thought?
    thought.present?
  end

  private

  # Your own breaths can't be reposted. A Page's post is the Page speaking, so
  # the person who runs the Page (or its bots) can still repost it.
  def cannot_reshare_own_post
    errors.add(:base, "You cannot reshare your own post") if user_id == post.user_id && post.page_id.nil?
  end

  def create_notification
    return if post.user == user

    notification = Notification.create(
      user: post.user,
      actor: user,
      notifiable: post,
      notification_type: :post_reshared
    )
    return if notification.persisted?

    Rails.logger.error(
      "[Reshare ##{id}] notification not created: #{notification.errors.full_messages.join(', ')}"
    )
  end
end
