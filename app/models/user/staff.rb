# frozen_string_literal: true

# Roles and the Brethreign Team: who may use the staff tools and the admin
# console's areas, who outranks whom, and the welcome team.
module User::Staff
  extend ActiveSupport::Concern

  # Members with a few breaths behind them are asked to join the welcome team.
  WELCOME_TEAM_INVITE_AFTER_BREATHS = 5

  # Extra parts of the admin console a team member works in, on top of
  # moderation, reports and testimonials. Admins have them all.
  STAFF_AREAS = {
    "social" => "Social media (Brethreign today, Celebrations, Golden breaths, Friday Night Live, Announcements, Site search, Feedback)",
    "toons" => "Toons studio (create and schedule Brethreign Toons episodes)"
  }.freeze

  included do
    has_many :sent_broadcasts, class_name: "Broadcast", foreign_key: :sender_id, dependent: :nullify
    has_many :office_conversations, dependent: :destroy

    # Told when someone posts for the first time, to say hello: every super
    # admin, plus members who joined the welcome team (Settings → Notifications).
    scope :welcome_team, -> { active.where("users.welcome_team OR users.role = ?", roles[:super_admin]) }
  end

  def admin_or_moderator?
    super_admin? || admin? || moderator?
  end

  # Brethreign admins can see members' contact details (to keep people safe);
  # members' privacy settings don't apply to them.
  def contact_privacy_exempt? = admin? || super_admin?

  # Brethreign Team: the founder's workers. A badge by their name, and the staff
  # tools in the admin console (moderation queue, reports, posting reels), not
  # the rest of it. Separate from the role ladder; only a super admin sets it.
  def team_member? = staff? && active?
  def can_use_staff_tools? = admin? || super_admin? || team_member?

  def staff_area?(area) = admin? || super_admin? || (team_member? && staff_areas.include?(area.to_s))

  # Strictly higher role than `other` (and never yourself).
  def outranks?(other)
    other.present? && other != self && self.class.roles.fetch(role) > self.class.roles.fetch(other.role)
  end
end
