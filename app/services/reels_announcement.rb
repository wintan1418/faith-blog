# frozen_string_literal: true

# One inbox message from the founder to every member: the "partner with us"
# sample reel, which plays right in the chat, with a short note and the links
# (partner/donate, what's coming, all reels). Sent to everyone on 2026-12-18,
# and to each new member after their welcome note. Once per person; running
# it again skips anyone who already has it.
#
#   ReelsAnnouncement.preview(user)   # the words one person would get
#   ReelsAnnouncement.deliver!        # => number sent
module ReelsAnnouncement
  FOUNDER = "wintan"
  REEL_CAPTION = /partner/i # the sample reel this message carries
  DONATE_URL = "https://brethreign.com/donation"
  FUTURE_URL = "https://brethreign.com/future"
  REELS_URL = "https://brethreign.com/reels"
  # New members get it too, right after the welcome note (WelcomeNote). Set to
  # false when Reels are switched on for everyone and this no longer fits.
  FOR_NEW_MEMBERS = true

  module_function

  def founder = User.find_by(username: FOUNDER)

  def reel
    Reel.published.where(sample: true).detect { |r| r.caption.to_s.match?(REEL_CAPTION) } ||
      Reel.published.order(created_at: :desc).first
  end

  def preview(user)
    name = user.display_name.to_s.split.first.presence || user.username
    <<~TEXT.strip
      Hi #{name} 👋

      Something new is coming to Brethreign: Reels 🎬
      Short videos, up to 90 seconds, about faith, work, family and everyday life, from people you know. Press play above for a first look.

      These are previews for now. To switch Reels on for everyone, and to bring the rest of what we're building (calls, podcasts, live rooms and a job board), we're looking for people to partner with us.

      💚 Partner with us: #{DONATE_URL}
      🔭 See what's coming: #{FUTURE_URL}
      🎬 Watch the reels: #{REELS_URL}

      Thank you for being part of Brethreign.
      Wintan
      Founder, Brethreign
    TEXT
  end

  def deliver!(users: User.active, quiet: false)
    who = founder or return 0
    clip = reel or return 0

    users.where.not(id: who.id).find_each.count do |user|
      conversation = Conversation.find_or_create_between!(who, user)
      next false if conversation.messages.where(sender: who, reel: clip).exists?

      conversation.messages.create!(sender: who, reel: clip, body: preview(user), quiet: quiet).persisted?
    rescue StandardError => e
      Rails.logger.warn("[reels announcement] user #{user.id} failed: #{e.class}: #{e.message}")
      false
    end
  end
end
