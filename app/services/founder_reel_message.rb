# frozen_string_literal: true

# Sends one reel from the founder into each member's inbox with a note written
# for them, once per person: anyone whose chat with the founder already holds
# this reel is skipped. Returns how many were sent. Used by ReelsAnnouncement
# and TogetherInvite.
module FounderReelMessage
  module_function

  def deliver!(from:, clip:, users:, quiet: false, log: "founder reel")
    return 0 if from.nil? || clip.nil?

    users.where.not(id: from.id).find_each.count do |user|
      conversation = Conversation.find_or_create_between!(from, user)
      next false if conversation.messages.where(sender: from, reel: clip).exists?

      conversation.messages.create!(sender: from, reel: clip, body: yield(user), quiet: quiet).persisted?
    rescue StandardError => e
      Rails.logger.warn("[#{log}] user #{user.id} failed: #{e.class}: #{e.message}")
      false
    end
  end
end
