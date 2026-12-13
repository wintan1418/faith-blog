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

  # Fresh code kills old invite links: for when one leaks beyond the group.
  def rotate_invite_code!
    update!(invite_code: self.class.generate_invite_code)
  end

  def self.generate_invite_code
    SecureRandom.base58(12)
  end

  private

  def ensure_slug
    return if slug.present?

    base = name.to_s.parameterize.presence || "community"
    self.slug = "#{base}-#{SecureRandom.hex(3)}"
  end

  def ensure_invite_code
    self.invite_code ||= self.class.generate_invite_code
  end
end
