# frozen_string_literal: true

# Brethren connections: the Brethren Card, connection requests, shared
# contact details, Brethren Packs, and the birthdays and work anniversaries
# of connections.
module User::Connections
  extend ActiveSupport::Concern

  # Connections celebrating a work anniversary show in the month's first week.
  WORK_ANNIVERSARY_DAYS = 7

  included do
    has_many :brethren_packs, dependent: :destroy
    has_many :brethren_pack_memberships, class_name: "BrethrenPackMember", dependent: :delete_all

    has_one :brethren_card, dependent: :destroy
    # People this member shared their contact details with, and who shared with them.
    has_many :contact_shares, foreign_key: :owner_id, inverse_of: :owner, dependent: :destroy
    has_many :received_contact_shares, class_name: "ContactShare", foreign_key: :viewer_id, inverse_of: :viewer, dependent: :destroy
    has_many :sent_connection_requests, class_name: "ConnectionRequest", foreign_key: :sender_id, dependent: :destroy
    has_many :received_connection_requests, class_name: "ConnectionRequest", foreign_key: :receiver_id, dependent: :destroy
  end

  def connected_with?(user)
    ConnectionRequest.connected?(self, user)
  end

  def connection_with(user)
    ConnectionRequest.between(self, user)
  end

  def pending_connection_from?(user)
    received_connection_requests.pending.exists?(sender: user)
  end

  def has_sent_connection_to?(user)
    sent_connection_requests.exists?(receiver: user)
  end

  # Ids of accepted connections, without loading the users.
  def connection_ids
    sent_connection_requests.accepted.pluck(:receiver_id) | received_connection_requests.accepted.pluck(:sender_id)
  end

  # Connections celebrating a birthday today (who chose to share it).
  def brethren_birthdays_today
    User.joins(:profile).includes(profile: { avatar_attachment: :blob })
        .where(id: connection_ids, profiles: { show_birthday: true })
        .merge(Profile.birthday_on(Profile.today_for_birthdays))
        .limit(5)
  end

  # Connections whose current role started in this month, a year or more ago.
  # Roles are stored by month, so the feed marks them in the month's first week.
  def brethren_work_anniversaries(today = Date.current)
    return Experience.none unless today.day <= WORK_ANNIVERSARY_DAYS

    Experience.where(user_id: connection_ids, current: true)
              .where("EXTRACT(MONTH FROM start_on) = ? AND EXTRACT(YEAR FROM start_on) < ?", today.month, today.year)
              .includes(user: { profile: { avatar_attachment: :blob } }).order(:start_on).limit(5)
  end

  # The member's own role with an anniversary this month, if any.
  def work_anniversary(today = Date.current)
    return nil unless today.day <= WORK_ANNIVERSARY_DAYS

    experiences.find { |e| e.current? && e.start_on && e.start_on.month == today.month && e.start_on.year < today.year }
  end

  def connections
    accepted_sent = sent_connection_requests.accepted.includes(:receiver).map(&:receiver)
    accepted_received = received_connection_requests.accepted.includes(:sender).map(&:sender)
    accepted_sent + accepted_received
  end

  def connections_count
    sent_connection_requests.accepted.count + received_connection_requests.accepted.count
  end

  # Number of incoming connection requests waiting on this user's reply.
  # Used by the navbar badge.
  def pending_connection_requests_count
    @pending_connection_requests_count ||= received_connection_requests.pending.count
  end
end
