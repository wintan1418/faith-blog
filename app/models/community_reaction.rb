# frozen_string_literal: true

# An emoji reaction on a community post or reply. A member may add several
# different emoji to the same thing, but each one only once.
class CommunityReaction < ApplicationRecord
  # The emoji offered in the picker, in order.
  CHOICES = %w[👍 ❤️ 🙏 😂 🎉 🔥 👀 ✅].freeze

  belongs_to :reactable, polymorphic: true
  belongs_to :user

  after_commit -> { breath = reactable.is_a?(CommunityReply) ? reactable.breath : reactable; breath&.community&.announce_change(breath.id, "react") }

  validates :emoji, inclusion: { in: CHOICES }
  validates :emoji, uniqueness: { scope: %i[reactable_type reactable_id user_id] }

  # Adds the reaction, or takes it back if the member had already given it.
  def self.toggle!(reactable, user, emoji)
    existing = find_by(reactable: reactable, user: user, emoji: emoji)
    existing ? existing.destroy! : create!(reactable: reactable, user: user, emoji: emoji)
  end

  # [[emoji, count, mine?], …] for one post or reply, in picker order.
  def self.summary(reactions, viewer)
    reactions.group_by(&:emoji).map { |emoji, list| [ emoji, list.size, list.any? { |r| r.user_id == viewer&.id } ] }
             .sort_by { |emoji, _, _| CHOICES.index(emoji) || CHOICES.size }
  end
end
