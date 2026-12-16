# frozen_string_literal: true

# A reply in the thread under a community post (CommunityBreath). Plain text
# with the same light formatting, @mentions and #channel links as a post.
class CommunityReply < ApplicationRecord
  include CommunityMentions

  belongs_to :breath, class_name: "CommunityBreath", foreign_key: :community_breath_id, counter_cache: :replies_count, inverse_of: :replies
  belongs_to :user
  has_many :reactions, class_name: "CommunityReaction", as: :reactable, dependent: :destroy

  validates :body, presence: true, length: { maximum: 2_000 }

  scope :oldest_first, -> { order(:created_at) }

  delegate :community, to: :breath

  def edited? = edited_at.present?
  def imported? = imported_name.present?
  def mention_channel = breath.channel

  after_create_commit :notify_thread
  after_update_commit :notify_new_mentions
  after_commit -> { community.announce_change(community_breath_id, "reply") }

  private

  # The post's author and everyone already in the thread hear about a reply;
  # people mentioned in it get the mention instead (CommunityMentions).
  def notify_thread
    mentioned = mentioned_members.pluck(:id)
    notify_mentions
    people = ([ breath.user_id ] + breath.replies.where.not(id: id).pluck(:user_id)).uniq - [ user_id ] - mentioned
    community.audience(channel: breath.channel, level: :mentions).where(id: people).find_each do |member|
      Notification.create!(user: member, actor: user, notifiable: self, notification_type: :community_reply)
    rescue StandardError => e
      Rails.logger.error("[CommunityReply] notify failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end
end
