# frozen_string_literal: true

# For one viewer: which members have them among "people I know" (follow them,
# have messaged them, or are connected), loaded once so a list of people needs
# a few queries rather than a few per row.
class LocalTimeAudience
  def initialize(viewer)
    @viewer = viewer
  end

  # Does this member know the viewer?
  def knows?(member) = known_ids.include?(member.id)

  def blocked?(member) = blocked_ids.include?(member.id)

  private

  def known_ids
    @known_ids ||= (follower_ids | messaged_me_ids | @viewer.connection_ids).to_set
  end

  def blocked_ids = @blocked_ids ||= @viewer.blocked_user_ids.to_set

  # Members who follow the viewer.
  def follower_ids = Follow.where(following_id: @viewer.id).pluck(:follower_id)

  # Members who have sent the viewer a message.
  def messaged_me_ids
    Message.where(conversation_id: ConversationParticipant.where(user_id: @viewer.id).select(:conversation_id))
           .where.not(sender_id: @viewer.id)
           .where(deleted_at: nil)
           .distinct
           .pluck(:sender_id)
  end
end
