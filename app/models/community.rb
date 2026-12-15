# frozen_string_literal: true

# A Community: a private group (a church, workplace, campus, family, friends)
# with its own stream (CommunityBreath) and a shared prayer list
# (CommunityPrayer). Everything inside is members-only; people join by invite
# link only (brethreign.com/c/<code>), which also brings new people onto
# Brethreign. Communities grew out of Prayer Circles; those are kind "prayer".
class Community < ApplicationRecord
  # kind => [label, icon]
  KINDS = {
    "church" => [ "Church", "church" ], "workplace" => [ "Workplace", "briefcase" ], "campus" => [ "Campus", "graduationcap" ],
    "family" => [ "Family", "heart" ], "friends" => [ "Friends", "handshake" ], "group" => [ "Group", "users" ],
    "prayer" => [ "Prayer circle", "pray" ], "founders" => [ "Founders", "rocket" ]
  }.freeze
  # What someone starting a community picks from (prayer circles are the old ones).
  CREATE_KINDS = %w[church founders workplace campus family friends group].freeze
  # Kinds that work as a team space: weekly check-ins and an asks-and-offers board.
  WORKSPACE_KINDS = %w[founders workplace church campus group].freeze

  enum :kind, { group: 0, church: 1, workplace: 2, campus: 3, family: 4, friends: 5, prayer: 6, founders: 7 }, prefix: :kind, validate: true

  belongs_to :owner, class_name: "User"

  has_many :community_memberships, dependent: :destroy
  has_many :members, through: :community_memberships, source: :user
  has_many :breaths, class_name: "CommunityBreath", dependent: :destroy
  has_many :prayers, class_name: "CommunityPrayer", dependent: :destroy
  has_many :channels, class_name: "CommunityChannel", dependent: :destroy
  has_many :checkins, class_name: "CommunityCheckin", dependent: :destroy
  has_many :asks, class_name: "CommunityAsk", dependent: :destroy
  has_many :email_invites, class_name: "CommunityEmailInvite", dependent: :destroy
  has_many :events, class_name: "CommunityEvent", dependent: :destroy
  has_many :join_requests, class_name: "CommunityJoinRequest", dependent: :destroy
  # Groups inside a community (cell groups, departments, teams): each is a
  # community of its own, open to the members of the one above it.
  belongs_to :parent, class_name: "Community", optional: true
  has_many :groups, class_name: "Community", foreign_key: :parent_id, dependent: :nullify, inverse_of: :parent

  # The colour a community wears: its tile, its menu and its buttons.
  ACCENTS = {
    "mint" => [ "Mint", "#3cdb9d", "#07120d" ], "gold" => [ "Gold", "#d4af59", "#07120d" ], "coral" => [ "Coral", "#ff7a5c", "#07120d" ],
    "sky" => [ "Sky", "#5cc8ff", "#07120d" ], "violet" => [ "Violet", "#a78bfa", "#07120d" ], "rose" => [ "Rose", "#f472b6", "#07120d" ]
  }.freeze
  GROUP_LIMIT = 30

  validates :accent, inclusion: { in: ACCENTS.keys }
  validates :meeting_times, length: { maximum: 160 }, allow_blank: true
  validates :location, length: { maximum: 160 }, allow_blank: true
  validate :parent_is_not_a_group

  def group? = parent_id.present?
  def accent_colour = ACCENTS.dig(accent, 1) || ACCENTS["mint"][1]

  validates :name, presence: true, length: { maximum: 60 }
  validates :description, length: { maximum: 500 }, allow_blank: true

  before_validation :ensure_slug, :ensure_invite_code, on: :create

  def to_param = slug
  def workspace? = WORKSPACE_KINDS.include?(kind)

  # The first channels a new community gets, by kind (the owner can change them).
  def create_starter_channels!
    CommunityChannel::STARTERS.fetch(kind, []).each_with_index { |name, i| channels.create!(name: name, position: i) }
  end
  # Prayer wording for churches, plain support wording for everyone else.
  def vocab = @vocab ||= Community::Vocabulary.for(kind)
  def starter_kit = @starter_kit ||= Community::StarterKit.new(self)
  def kind_label = KINDS.dig(kind, 0) || "Group"
  def kind_icon = KINDS.dig(kind, 1) || "users"

  def member?(user)
    return false unless user

    community_memberships.exists?(user_id: user.id)
  end

  def owned_by?(user)
    user.present? && owner_id == user.id
  end

  def membership_of(user)
    return unless user

    (@memberships_by_user ||= {})[user.id] ||= community_memberships.find_by(user_id: user.id)
  end

  # Owner or admin: runs the community.
  def leader?(user) = membership_of(user)&.leader? || false
  # Owner, admin or moderator: keeps order.
  def staff?(user) = membership_of(user)&.staff? || false

  # Channels this person can see: every open one, and the private ones they
  # were added to (owners and admins see them all).
  def visible_channels(user)
    return channels if leader?(user)

    channels.where(private: false).or(channels.where(id: CommunityChannelMember.where(user_id: user&.id).select(:community_channel_id)))
  end

  # Posts this person can see: General, and the channels they can see.
  def visible_breaths(user)
    return breaths if leader?(user) || !channels.exists?(private: true)

    breaths.where(channel_id: nil).or(breaths.where(channel_id: visible_channels(user).select(:id)))
  end

  # Who to alert about something posted in `channel` (nil is General).
  #   level :everything  people who want every post, and have not muted the channel
  #   level :mentions    also people on "mentions and replies"
  # Muted members never hear. In a private channel, only people who can see it.
  def audience(channel: nil, level: :everything, except: [])
    scope = community_memberships.where.not(user_id: Array(except)).where.not(notify: :muted)
    scope = scope.where(notify: :everything) if level == :everything
    if channel&.private?
      scope = scope.where(user_id: channel.channel_members.select(:user_id)).or(scope.where(role: %i[owner admin]))
    end
    scope = scope.where.not("muted_channel_ids @> ?", [ channel.id ].to_json) if channel && level == :everything
    User.where(id: scope.select(:user_id))
  end

  # Tells everyone with this community open that a post changed, so their
  # page fetches it afresh (each person gets it rendered for them, so nobody
  # is sent something they may not see). kind: "post", "reply", "react",
  # "edit" or "remove".
  def announce_change(breath_id, kind)
    Turbo::StreamsChannel.broadcast_stream_to(
      self, :live, content: %(<turbo-stream action="community_live" target="cw-post-#{breath_id.to_i}" data-kind="#{ERB::Util.html_escape(kind)}"></turbo-stream>)
    )
  rescue StandardError => e
    Rails.logger.error("[Community] live signal failed: #{e.class}: #{e.message}")
  end

  # Fresh code kills old invite links: for when one leaks beyond the group.
  def rotate_invite_code!
    update!(invite_code: self.class.generate_invite_code)
  end

  def self.generate_invite_code
    SecureRandom.base58(12)
  end

  private

  # One level only: a group does not have groups of its own.
  def parent_is_not_a_group
    errors.add(:base, "A group can't have groups of its own") if parent&.group?
  end

  def ensure_slug
    return if slug.present?

    base = name.to_s.parameterize.presence || "community"
    self.slug = "#{base}-#{SecureRandom.hex(3)}"
  end

  def ensure_invite_code
    self.invite_code ||= self.class.generate_invite_code
  end
end
