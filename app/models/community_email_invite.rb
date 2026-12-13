# frozen_string_literal: true

# An invite the owner sent by email, so a whole group can be brought across at
# once. One per address per community; capped per day so it can't be used to spam.
class CommunityEmailInvite < ApplicationRecord
  DAILY_LIMIT = 150
  NOTE_LIMIT = 300

  belongs_to :community
  belongs_to :inviter, class_name: "User"

  normalizes :email, with: ->(e) { e.strip.downcase }
  validates :email, presence: true, format: URI::MailTo::EMAIL_REGEXP, length: { maximum: 200 }, uniqueness: { scope: :community_id }

  Result = Struct.new(:sent, :skipped, :invalid, :over_limit, keyword_init: true)

  # Sends to every new, valid address in the pasted text. Returns what happened.
  def self.send_batch(community:, inviter:, text:, note: nil)
    raw = text.to_s.split(/[\s,;]+/).map { |e| e.delete("<>").strip.downcase }.compact_blank.uniq.first(1000)
    valid, invalid = raw.partition { |e| e.match?(URI::MailTo::EMAIL_REGEXP) }
    known = community.members.where(email: valid).pluck(:email) + where(community: community, email: valid).pluck(:email)
    fresh = valid - known
    room = [ DAILY_LIMIT - where(community: community, created_at: 24.hours.ago..).count, 0 ].max
    sending = fresh.first(room)
    note = note.to_s.strip.first(NOTE_LIMIT).presence
    sending.each do |email|
      invite = create!(community: community, inviter: inviter, email: email)
      CommunityInviteMailer.with(invite: invite, note: note).invite.deliver_later
    end
    Result.new(sent: sending.size, skipped: valid.size - fresh.size, invalid: invalid.size, over_limit: fresh.size - sending.size)
  end
end
