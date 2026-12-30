# frozen_string_literal: true

class User < ApplicationRecord
  include AccountSecurity
  include LocalTimekeeping
  include QuietHours

  # Devise modules
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :trackable, :omniauthable, :lockable,
         omniauth_providers: [ :google_oauth2 ]

  # Enums
  enum :role, { member: 0, moderator: 1, admin: 2, super_admin: 3 }

  # Associations (and the methods that go with them) by domain: see app/models/user/.
  has_one :profile, dependent: :destroy
  include Following
  include ProfessionalProfile
  include Breaths
  has_one :testimonial, dependent: :destroy
  include Pages

  validates :accent_color, inclusion: { in: ->(_) { AccentPalette.slugs } }, allow_blank: true
  validates :community_theme, inclusion: { in: ->(_) { CommunityTheme.slugs } }
  validates :community_text_size, inclusion: { in: ->(_) { CommunityTheme.size_slugs } }
  include Games
  include Rewards
  has_many :brotherly_uses, dependent: :delete_all
  has_many :pathway_progresses, dependent: :delete_all
  include BibleReading
  include Engagement
  has_many :resources, dependent: :destroy
  include Alerts
  include Moderation
  include Staff
  has_many :city_changes, dependent: :delete_all
  include Communities
  # Their own recent searches go with them; the anonymous search log keeps
  # the words but forgets who searched.
  has_many :recent_searches, dependent: :delete_all
  has_many :search_queries, dependent: :nullify
  include Stories
  include Reels
  include Messaging
  include Invitations
  include RoomMemberships
  include Connections
  include Presence
  include FeedPreferences
  include OauthSignIn

  # Validations
  validates :username, presence: true, uniqueness: { case_sensitive: false },
                       length: { minimum: 3, maximum: 30 },
                       format: { with: /\A[a-zA-Z0-9_]+\z/,
                                 message: "may only use letters, numbers, or underscores — no spaces, hyphens, or punctuation" }

  # Callbacks
  after_create :create_profile
  after_create :create_brethren_card
  after_create :ensure_risk_profile
  after_create_commit :announce_join
  after_create_commit :send_welcome_note
  after_create_commit :accept_pending_invitations
  after_create_commit { AmbassadorApplication.claim_for(self) } # volunteers who signed up before joining

  # Scopes
  # Members (the site health check's account never appears in member lists).
  scope :active, -> { where(active: true).where.not(email: SiteHealthCheck::EMAIL) }
  scope :verified, -> { where.not(verified_at: nil) }

  # Member search. Usernames are public handles, so they always match; bio,
  # location and faith background only match on public profiles (a private
  # profile's details must not be discoverable by probing search). Email is
  # never searchable — that would be an address-confirmation oracle.
  def self.member_search(query)
    pattern = "%#{sanitize_sql_like(query.to_s)}%"
    left_joins(:profile).where(
      "users.username ILIKE :q OR (COALESCE(profiles.public_profile, TRUE) AND " \
      "(profiles.bio ILIKE :q OR (profiles.location ILIKE :q AND profiles.city_visibility = 0) OR profiles.faith_background ILIKE :q))",
      q: pattern
    )
  end

  # Instance methods
  def display_name
    username
  end

  # Set when the app (not the member) assigns a random password — OAuth
  # sign-ups and account linking — so password_chosen_at stays NULL.
  attr_accessor :password_generated

  before_save :track_password_chosen, if: :will_save_change_to_encrypted_password?

  # The member knows a password they picked themselves (and so can be asked
  # for it before changing email / password).
  def password_known? = password_chosen_at.present?

  def reload(*)
    @postable_pages = nil
    @blocking_ids = @blocked_user_ids = nil
    remove_instance_variable(:@local_zone) if defined?(@local_zone)
    super
  end

  # Never put the account email, password hash or tokens into a JSON
  # rendering by accident.
  SERIALIZE_EXCEPT = %w[email unconfirmed_email encrypted_password reset_password_token confirmation_token
                        unlock_token uid current_sign_in_ip last_sign_in_ip].freeze

  def serializable_hash(options = nil)
    options = (options || {}).dup
    options[:except] = Array(options[:except]).map(&:to_s) | SERIALIZE_EXCEPT
    super(options)
  end

  # Has this member ever signed in from the Android or iPhone app?
  def uses_app?
    UserDevice.where(user_id: id, platform: %w[android_app ios_app]).exists?
  end

  # The account the site health check signs in as (SiteHealthCheck).
  def site_monitor? = email == SiteHealthCheck::EMAIL

  def active_for_authentication?
    super && active?
  end

  def inactive_message
    active? ? super : :inactive
  end

  validate :username_is_clean, if: :will_save_change_to_username?

  def username_is_clean
    errors.add(:username, "isn't allowed. Please choose another") if CleanLanguage.offensive?(username.to_s.tr("_", " "))
  end

  validate :email_not_disposable, on: :create

  def email_not_disposable
    errors.add(:email, "from a throwaway email service can't be used. Please use your personal email") if DisposableEmail.disposable?(email)
  end

  def track_password_chosen
    self.password_chosen_at = password_generated ? nil : Time.current
    self.password_generated = false
  end

  private

  def create_profile
    build_profile.save
  end

  def create_brethren_card
    build_brethren_card.save(validate: false)
  end

  def ensure_risk_profile
    build_risk_profile.save unless risk_profile
  end

  def send_welcome_note
    return if site_monitor?
    WelcomeNoteJob.perform_later(self)
  rescue StandardError => e
    Rails.logger.warn("[User##{id}] welcome note failed: #{e.class}: #{e.message}")
  end

  def announce_join
    return if site_monitor?
    Announcement.create(
      kind: :new_member,
      user: self,
      title: "#{username} just joined Brethreign",
      published_at: Time.current,
      expires_at: 14.days.from_now
    )
  rescue StandardError => e
    Rails.logger.warn("[User##{id}] announce_join failed: #{e.class}: #{e.message}")
  end
end
