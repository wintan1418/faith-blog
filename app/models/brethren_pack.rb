# frozen_string_literal: true

# A Brethren Pack: a list of people a member puts together and shares, e.g.
# "Founders in the US" or "Designers in Lagos". Anyone with the link sees it,
# and a member can follow everyone in it with one tap.
#
# Only people who could be found on People anyway are listed: active members
# with a public profile who are not under 18. Each viewer also loses anyone
# they blocked or who blocked them (#people_for).
class BrethrenPack < ApplicationRecord
  MAX_MEMBERS = 50
  FEATURED_ON_PEOPLE = 3

  belongs_to :user
  has_many :pack_members, -> { order(:position, :id) }, class_name: "BrethrenPackMember", dependent: :delete_all,
                                                         inverse_of: :brethren_pack
  has_many :members, through: :pack_members, source: :user

  normalizes :title, with: ->(value) { value.to_s.squish }
  normalizes :description, with: ->(value) { value.to_s.strip.presence }

  validates :title, presence: true, length: { in: 3..60 }
  validates :description, length: { maximum: 280 }
  validates :slug, presence: true, uniqueness: true
  validate :clean_words

  before_validation { self.slug ||= self.class.new_slug }

  scope :featured, -> { where.not(featured_at: nil).order(featured_at: :desc) }
  scope :by_active_owner, -> { where(user_id: User.active.select(:id)) }

  def self.new_slug
    loop do
      slug = SecureRandom.alphanumeric(10).downcase
      return slug unless exists?(slug: slug)
    end
  end

  # Members anyone may be shown in a pack (and may be added to one).
  def self.listable_users
    User.active.where(id: Profile.where.not(public_profile: false).adults_or_unknown.select(:user_id))
  end

  def self.listable?(user)
    user.present? && listable_users.exists?(id: user.id)
  end

  # Packs on People: the ones we picked, or else the newest with a few people in.
  def self.for_people_page(limit = FEATURED_ON_PEOPLE)
    shown = by_active_owner.where("members_count >= 3").includes(:user)
    picked = shown.featured.limit(limit).to_a
    return picked if picked.size >= limit

    picked + shown.where.not(id: picked.map(&:id)).order(updated_at: :desc).limit(limit - picked.size).to_a
  end

  def to_param = slug

  def owned_by?(viewer) = viewer.present? && viewer.id == user_id

  def featured? = featured_at.present?

  def full? = pack_members.size >= MAX_MEMBERS

  # The people this viewer sees, in the order the owner put them.
  def people_for(viewer)
    people = self.class.listable_users.where(id: pack_members.select(:user_id))
    people = people.where.not(id: viewer.blocked_user_ids) if viewer&.blocked_user_ids&.any?
    order = pack_members.pluck(:user_id).each_with_index.to_h
    people.includes(profile: { avatar_attachment: :blob }).sort_by { |person| order.fetch(person.id, 0) }
  end

  # Adds someone (owner's pick), unless they can't be listed or the pack is full.
  # Returns the member row, or nil with the reason in #errors.
  def add_person(person)
    if !self.class.listable?(person)
      errors.add(:base, "That person can't be added to a pack.")
    elsif user.blocked_user_ids.include?(person.id)
      errors.add(:base, "That person can't be added to a pack.")
    elsif pack_members.exists?(user_id: person.id)
      errors.add(:base, "#{person.display_name} is already in this pack.")
    elsif full?
      errors.add(:base, "A pack holds up to #{MAX_MEMBERS} people.")
    else
      return pack_members.create!(user: person, position: (pack_members.maximum(:position) || 0) + 1)
    end
    nil
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  def remove_person(person)
    pack_members.where(user_id: person.id).delete_all
    refresh_members_count
  end

  def refresh_members_count
    update_column(:members_count, pack_members.count)
  end

  # Follows everyone this viewer sees in the pack. Returns how many are new.
  def follow_all_for(viewer)
    people_for(viewer).reject { |person| person.id == viewer.id }.count { |person| viewer.follow(person) }
  end

  private

  def clean_words
    errors.add(:base, CleanLanguage::MESSAGE) if CleanLanguage.offensive?([ title, description ].compact.join(" "))
  end
end
