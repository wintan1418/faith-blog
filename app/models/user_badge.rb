# frozen_string_literal: true

# Spiritual and community milestones. The catalog defines each badge and
# the condition that earns it; `check!` awards anything newly earned and
# notifies the user. Conditions are cheap count/exists queries, safe to
# re-run on every trigger.
class UserBadge < ApplicationRecord
  belongs_to :user
  has_many :notifications, as: :notifiable, dependent: :destroy

  validates :slug, presence: true, uniqueness: { scope: :user_id }

  # `emoji` is for push and email text; `icon` is what the site shows.
  CATALOG = {
    # Given by the team, not counted: an admin marks the volunteer "Active"
    # in Admin → Ambassadors (AmbassadorApplication#sync_badge).
    "ambassador" => {
      name: "Brethreign Ambassador", emoji: "🌍", icon: "globe",
      blurb: "Shares Brethreign in their nation as a volunteer ambassador",
      earned: ->(u) { AmbassadorApplication.status_active.where(user_id: u.id).exists? }
    },
    "first_breath" => {
      name: "First Breath", emoji: "🌱", icon: "sprout",
      blurb: "Published your first breath",
      earned: ->(u) { u.posts.published.exists? }
    },
    "streak_7" => {
      name: "Seven Days of Breath", emoji: "🔥", icon: "flame",
      blurb: "Breathed seven days in a row",
      earned: ->(u) { u.current_breath_streak.to_i >= 7 }
    },
    "streak_30" => {
      name: "Faithful Month", emoji: "🌟", icon: "calendar",
      blurb: "A thirty-day breath streak",
      earned: ->(u) { u.current_breath_streak.to_i >= 30 }
    },
    "encourager" => {
      name: "Encourager", emoji: "💪", icon: "heart",
      blurb: "Gave 100 reactions to the brethren",
      earned: ->(u) { Like.where(user: u).count >= 100 }
    },
    "prayer_warrior" => {
      name: "Prayer Warrior", emoji: "🙏", icon: "pray",
      blurb: "Joined 10 prayer chains",
      earned: ->(u) { PrayerIntercession.where(user: u).count >= 10 }
    },
    "testimony" => {
      name: "Testimony", emoji: "🕊️", icon: "answered",
      blurb: "A prayer you shared was answered",
      earned: ->(u) { u.posts.where(prayer_status: :prayer_answered).exists? }
    },
    "voice_in_the_assembly" => {
      name: "Voice in the Assembly", emoji: "🧵", icon: "comment",
      blurb: "Added 25 comments to the conversation",
      earned: ->(u) { Comment.where(user: u).count >= 25 }
    },
    "scholar" => {
      name: "Scholar", emoji: "📖", icon: "bookopen",
      blurb: "Played 10 rounds in the games room",
      earned: ->(u) { u.game_attempts.count >= 10 }
    },
    "perfect_round" => {
      name: "Perfect Round", emoji: "🎯", icon: "target",
      blurb: "A flawless game round (5+ questions)",
      earned: ->(u) { u.game_attempts.where("score = max_score AND max_score >= 5").exists? }
    },
    "bible_7" => {
      name: "A Week in the Word", emoji: "📖", icon: "bookopen",
      blurb: "Read the Bible seven days in a row",
      earned: ->(u) { u.bible_habit&.longest_streak.to_i >= 7 }
    },
    "bible_30" => {
      name: "A Month in the Word", emoji: "📖", icon: "bookopen",
      blurb: "A thirty-day Bible reading streak",
      earned: ->(u) { u.bible_habit&.longest_streak.to_i >= 30 }
    },
    "bible_100" => {
      name: "Rooted", emoji: "🌳", icon: "tree",
      blurb: "Read the Bible a hundred days in a row",
      earned: ->(u) { u.bible_habit&.longest_streak.to_i >= 100 }
    },
    "bible_365" => {
      name: "A Year in the Word", emoji: "🌿", icon: "cedar",
      blurb: "A full year of reading the Bible every day",
      earned: ->(u) { u.bible_habit&.longest_streak.to_i >= 365 }
    },
    "grateful_7" => {
      name: "A Week of Thanks", emoji: "🙏", icon: "pray",
      blurb: "Seven days of #31DaysOfGrateful",
      earned: ->(u) { GratitudeEntry.where(user: u).group(:year).having("COUNT(*) >= 7").exists? }
    },
    "grateful_31" => {
      name: "Grateful Heart", emoji: "🎄", icon: "sparkles",
      blurb: "Finished all 31 days of #31DaysOfGrateful",
      earned: ->(u) { GratitudeEntry.where(user: u).group(:year).having("COUNT(*) >= 31").exists? }
    },
    "together_7" => {
      name: "A Week Together", emoji: "🤝", icon: "handshake",
      blurb: "Seven days of 21 Days Together",
      earned: ->(u) { TogetherDay.where(user: u).group(:year).having("COUNT(*) >= 7").exists? }
    },
    "together_21" => {
      name: "21 Days Together", emoji: "🌟", icon: "sparkles",
      blurb: "Finished all 21 days of 21 Days Together",
      earned: ->(u) { TogetherDay.where(user: u).group(:year).having("COUNT(*) >= 21").exists? }
    },
    "job_ready" => {
      name: "Job-ready", emoji: "🚀", icon: "rocket",
      blurb: "Finished all four stages of a Tech Bro pathway",
      earned: ->(u) { Pathways.job_ready?(u) }
    },
    "gatherer" => {
      name: "Gatherer", emoji: "🤝", icon: "handshake",
      blurb: "Someone you invited joined the brethren",
      earned: ->(u) { Invitation.accepted.where(inviter: u).exists? }
    }
  }.freeze

  def self.check!(user)
    return unless user

    earned_slugs = where(user: user).pluck(:slug)
    CATALOG.each do |slug, badge|
      next if earned_slugs.include?(slug)
      next unless badge[:earned].call(user)

      awarded = create!(user: user, slug: slug, awarded_at: Time.current)
      Seeds.badge_awarded(awarded)
      Notification.create(
        user: user,
        actor: user,
        notifiable: awarded,
        notification_type: :badge_earned
      )
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      # Raced with another trigger — the badge exists, which is all we want.
    end
  end

  def info
    CATALOG[slug] || { name: slug.humanize.delete_suffix(" badge"), emoji: "✦", icon: "trophy", blurb: "" }
  end
end
