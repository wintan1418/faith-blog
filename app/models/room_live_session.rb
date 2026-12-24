# frozen_string_literal: true

# A Room going live for a while: a prayer call, a Q&A, a watch-along. The
# Room glows and a "Join live" pill shows above the feed until it ends.
class RoomLiveSession < ApplicationRecord
  LENGTHS = [ 30, 60, 90, 120 ].freeze # minutes a host can choose
  CACHE_KEY = "rooms:live-now"

  belongs_to :room
  belongs_to :started_by, class_name: "User", optional: true # nil once that host leaves Brethreign
  has_many :joins, class_name: "RoomLiveJoin", dependent: :delete_all

  normalizes :title, with: ->(text) { text.to_s.squish }
  normalizes :link, with: ->(url) { url.to_s.strip.presence }

  validates :title, presence: true, length: { maximum: 80 }
  validates :ends_at, presence: true
  validates :link, length: { maximum: 500 }, format: { with: %r{\Ahttps://[^\s]+\z}, message: "must start with https://" }, allow_nil: true
  validate :one_at_a_time, on: :create

  scope :live, -> { where(ends_at: Time.current..) }

  # Going live or ending shows at once, here and in the glass bar row.
  after_commit :forget_cached_live


  def live? = ends_at.future?

  def end!
    update!(ends_at: Time.current)
  end

  # Someone opened the Room while it's live. Counted once each.
  def joined_by!(user)
    return unless user && live?

    joins.find_or_create_by!(user: user)
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  # What the glow and the pill need about one live Room. Plain values, so
  # they cache safely across deploys.
  Now = Data.define(:id, :room_id, :room_name, :room_slug, :title, :ends_at, :joins_count) do
    def live? = ends_at.future?
  end

  # The public Rooms live right now, most joined first, looked up once a
  # minute (it's shown on every page through the glass bar). It never breaks
  # a page: with the cache down it looks them up directly, and if that fails
  # too, nothing is live.
  def self.now
    sessions = begin
      Rails.cache.fetch(CACHE_KEY, expires_in: 1.minute) { look_up_now }
    rescue StandardError => e
      Rails.logger.warn("[live-rooms] cache unavailable (#{e.class}: #{e.message}); looking up directly")
      begin
        look_up_now
      rescue StandardError
        []
      end
    end
    sessions.select(&:live?)
  end

  def self.look_up_now
    live.joins(:room).merge(Room.public_rooms).includes(:room).order(joins_count: :desc, created_at: :asc).map do |session|
      Now.new(id: session.id, room_id: session.room_id, room_name: session.room.name, room_slug: session.room.slug,
              title: session.title, ends_at: session.ends_at, joins_count: session.joins_count)
    end
  end
  private_class_method :look_up_now

  # { room_id => Now } for the Rooms on a page.
  def self.by_room
    now.index_by(&:room_id)
  end

  private
  def forget_cached_live
    Rails.cache.delete_multi([ CACHE_KEY, "glass-bar:live-event" ])
  rescue StandardError => e
    Rails.logger.warn("[live-rooms] couldn't clear the cache (#{e.class}); it expires within a minute")
  end

  def one_at_a_time
    return unless room && RoomLiveSession.live.exists?(room: room)

    errors.add(:base, "This Room is already live")
  end
end
