# frozen_string_literal: true

# "Sarah is typing…" in a community channel. People looking at the same
# channel (or at General) see each other typing; a private channel's typing
# only reaches the people who can see it.
class CommunityTypingChannel < ApplicationCable::Channel
  def subscribed
    @community = current_user.communities.find_by!(slug: params[:community])
    @room = params[:room].present? ? @community.visible_channels(current_user).find_by!(slug: params[:room]).id : "general"
    stream_for [ @community, @room ]
  rescue ActiveRecord::RecordNotFound
    reject
  end

  def typing(data)
    CommunityTypingChannel.broadcast_to([ @community, @room ], user_id: current_user.id,
                                                                name: current_user.display_name.presence || current_user.username,
                                                                typing: ActiveModel::Type::Boolean.new.cast(data["typing"]))
  rescue StandardError => e
    # A missed typing ping costs nothing; never let one fill the log.
    Rails.logger.warn("[CommunityTypingChannel] #{e.class}: #{e.message}")
  end
end
