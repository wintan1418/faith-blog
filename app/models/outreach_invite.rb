# frozen_string_literal: true

# One founder invitation to an organisation ("bring your community to
# Brethreign"), sent from Admin → Outreach. The email carries a tracked start
# link (/start/<token>): when someone follows it and creates a community, the
# community is credited to this invite. Opted-out addresses are never emailed.
class OutreachInvite < ApplicationRecord
  RESEND_AFTER = 30.days
  PLACEHOLDER_LINK = "{{invite_link}}"

  enum :kind, { church: 0, organisation: 1, campus: 2, workplace: 3, other: 4 }, prefix: :kind, validate: true
  enum :status, { draft: 0, queued: 1, sent: 2, failed: 3 }, validate: true
  # email: written and sent from the admin. link: a tracked start link the
  # founder copies or shares himself (WhatsApp, LinkedIn, in person).
  # member: any member's reusable "invite a leader or organisation" link
  # (Invite friends → Invite a leader); it opens a short landing page.
  enum :channel, { email: 0, link: 1, member: 2 }, prefix: :by, validate: true

  belongs_to :sent_by, class_name: "User", optional: true
  belongs_to :community, optional: true

  before_validation :normalize
  before_validation :ensure_token, on: :create

  validates :organisation_name, presence: true, length: { maximum: 150 }
  validates :contact_name, length: { maximum: 120 }
  validates :email, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }, if: :by_email?
  validates :email, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true, if: :by_link?
  validates :subject, presence: true, length: { maximum: 200 }, if: :by_email?
  validates :body, presence: true, length: { maximum: 10_000 }, if: :by_email?
  validates :token, presence: true, uniqueness: true

  scope :recent, -> { order(created_at: :desc) }
  scope :listed, -> { where(founder_link: false).where.not(channel: :member) }

  # The admin's own reusable link (one each), made the first time it's needed.
  def self.founder_link_for(admin)
    find_or_create_by!(sent_by: admin, founder_link: true) do |invite|
      invite.channel = :link
      invite.kind = :other
      invite.organisation_name = "Shared link (#{admin.display_name})"
      invite.status = :sent
      invite.sent_at = Time.current
    end
  rescue ActiveRecord::RecordNotUnique
    find_by!(sent_by: admin, founder_link: true)
  end

  # A member's own reusable leader-invite link (one each), made the first
  # time they open the "Invite a leader or organisation" tab.
  def self.member_link_for(user)
    find_or_create_by!(sent_by: user, channel: :member) do |invite|
      invite.kind = :other
      invite.organisation_name = "Member link (@#{user.username})"
      invite.status = :sent
      invite.sent_at = Time.current
    end
  rescue ActiveRecord::RecordNotUnique
    find_by!(sent_by: user, channel: :member)
  end

  # Ready-to-paste messages with this invite's tracked link filled in.
  def share_text(host: default_host)
    return member_share_text(host: host) if by_member?

    hello = contact_name.present? ? "Hello #{contact_name}" : "Hello"
    group = organisation_name.present? && !founder_link? ? organisation_name : "church, organisation or team"
    <<~TEXT.strip
      #{hello}, I'm Juwon, founder of Brethreign 👋

      Brethreign is a kind social and professional network: people share updates, build professional profiles, find jobs and learn free tech skills, in a safe space where faith is welcome. #{reach_line}

      We've just launched Communities: a free, private space for your #{group}, with one invite link. Your people sign up and land straight inside, already members. You also get ready-made invite messages and a printable QR poster.

      Would you like to start one? It takes a minute:
      👉 #{start_url(host: host)}
    TEXT
  end

  # A member's neutral message to a pastor, manager, club leader or business
  # owner: no founder voice, no church-only wording.
  def member_share_text(host: default_host)
    sign_off = sent_by&.display_name.to_s.split.first.presence
    <<~TEXT.strip
      Hi! I use Brethreign, a kind social and professional network. They've just launched free private Communities: one link brings your whole team, club, church or organisation into its own space, with announcements, conversations and a shared support list.

      I think it'd be great for your group. Have a look, it takes a minute to start one: #{start_url(host: host)}#{"\n\n– #{sign_off}" if sign_off}
    TEXT
  end

  def linkedin_text(host: default_host)
    return member_share_text(host: host) if by_member?

    hi = contact_name.present? ? "Hi #{contact_name}" : "Hi"
    who = organisation_name.present? && !founder_link? ? organisation_name : "your organisation"
    "#{hi}, I'm building Brethreign, a social + professional network for kind conversations about work, life and faith. " \
      "We've just launched free private Communities: one invite link brings your whole team, church or organisation in, with an invite kit and QR poster ready. " \
      "Would #{who} like one? You can start in a minute: #{start_url(host: host)}"
  end

  def opted_out? = OutreachOptOut.opted_out?(email)

  # Another invite to this address went out in the last 30 days.
  def recently_sent_elsewhere?
    return false if email.blank?

    self.class.by_email.where("lower(email) = ?", email.to_s.downcase).where.not(id: id)
        .where(status: %i[queued sent]).where(sent_at: RESEND_AFTER.ago..).exists?
  end

  def sendable? = by_email? && (draft? || failed?)

  def start_url(host: default_host) = Rails.application.routes.url_helpers.outreach_start_url(token: token, host: host)
  def opt_out_url(host: default_host) = Rails.application.routes.url_helpers.outreach_opt_out_url(token: token, host: host)

  # The body as it will be sent: the tracked link in place of {{invite_link}}.
  def rendered_body(host: default_host) = body.to_s.gsub(PLACEHOLDER_LINK, start_url(host: host))

  # The founder's formal email, ready to personalise. [Name] and
  # [Organisation] are filled in live as the admin types (and stay editable).
  def self.template_subject = "A free private community for [Organisation] on Brethreign"

  def self.reach_numbers = (LandingNumbers.current rescue LandingNumbers.new)

  def self.template_body
    numbers = reach_numbers
    reach = numbers.any? ? "Today we have #{numbers.members} members in #{numbers.countries} countries, on the web, iPhone and Android." : "We're on the web, iPhone and Android."
    <<~TEXT
      Dear [Name],

      I'm Juwon Oluwadare, founder of Brethreign (brethreign.com), a social and professional network built for kind, sane conversations about work, life and faith. Members share updates, build professional profiles and portfolios, find remote jobs and learn free tech skills, with AI and human moderation keeping it safe. #{reach}

      I'm writing because we've just launched Communities, and I believe it could serve [Organisation] well:
      • A free, private space only your members can see: announcements, updates and conversations
      • One invite link: new people sign up and land straight inside your community
      • A ready-made invite kit: messages for WhatsApp, email and announcements, plus a printable QR poster
      • Your members also get everything Brethreign offers: professional profiles, jobs, courses, live events and more

      I'd be glad to set it up with you in a short call, or you can start in a minute here: #{PLACEHOLDER_LINK}

      You can see what we have today here: https://claude.ai/artifact/AVUW4auGd3Rwo5suSe1Xyx
      And what we're building next: https://claude.ai/artifact/2YS3N91QiZQStyqUGiako2
      If you'd like to support the work, our giving page is https://brethreign.com/donation

      Warm regards,
      Juwon Oluwadare
      Founder, Brethreign · @wintan on Brethreign
      brethreign.com
    TEXT
  end

  def self.with_template(sent_by:)
    new(sent_by: sent_by, kind: :church, channel: :email, subject: template_subject, body: template_body)
  end

  private

  def reach_line
    numbers = self.class.reach_numbers
    numbers.any? ? "#{numbers.members} members in #{numbers.countries} countries and growing." : "Free on the web, iPhone and Android."
  end

  def default_host = Rails.application.config.action_mailer.default_url_options&.dig(:host) || "brethreign.com"

  def normalize
    self.email = email.to_s.strip.downcase.presence
    self.organisation_name = organisation_name.to_s.strip
    self.contact_name = contact_name.to_s.strip.presence
  end

  def ensure_token
    self.token ||= SecureRandom.urlsafe_base64(16)
  end
end
