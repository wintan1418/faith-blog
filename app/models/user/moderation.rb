# frozen_string_literal: true

# Reports, moderation records and the trust that lets a proven author skip
# the AI gate.
module User::Moderation
  extend ActiveSupport::Concern

  # Trust threshold for skipping the AI moderation gate on new breaths.
  TRUSTED_BREATHER_POSTS = 20

  included do
    has_many :reviewed_reports, class_name: "Report", foreign_key: :reviewed_by_id, dependent: :nullify
    has_many :approved_resources, class_name: "Resource", foreign_key: :approved_by_id, dependent: :nullify
    has_many :reports, foreign_key: :reporter_id, dependent: :destroy
    has_many :reports_about, class_name: "Report", as: :reportable, dependent: :destroy
    has_many :moderation_logs, foreign_key: :moderator_id, dependent: :nullify
    has_one  :risk_profile, class_name: "UserRiskProfile", dependent: :destroy
    has_many :ai_moderation_reviews, dependent: :nullify
  end

  # The founder's account (super admin) isn't run through the word filter or
  # the AI moderators: they were flagging the founder's own chats.
  def moderation_exempt? = super_admin?

  # A proven author: staff, or a clean track record — enough approved
  # breaths, a clear risk profile, and nothing the AI or a moderator has
  # flagged in the last 90 days. Trusted authors publish without an AI
  # call; everyone else keeps the full gate.
  def trusted_breather?
    return true if admin_or_moderator?
    return false unless risk_profile&.clear?
    return false if posts.where(moderation_status: :approved).count < TRUSTED_BREATHER_POSTS

    AiModerationReview.where(user_id: id, status: %i[flagged actioned])
                      .where(reviewed_at: 90.days.ago..)
                      .none?
  end

  # Only the super admin may see who wrote an anonymous post.
  def can_unmask_anonymous? = super_admin?
end
