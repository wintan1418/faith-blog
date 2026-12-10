# frozen_string_literal: true

# A private link that hands a prepared page to its leader: Brethreign sets the
# page up (Admin → Outreach → Prepare a page), sends /claim/<token>, and
# whoever claims it becomes the page's owner. Single use, 30 days, revocable.
# Until it's claimed the page stays hidden (Page#prepared?) and its first
# posts stay drafts.
class PageClaim < ApplicationRecord
  LIFETIME = 30.days

  class NotClaimable < StandardError; end

  belongs_to :page
  belongs_to :prepared_by, class_name: "User"
  belongs_to :claimed_by, class_name: "User", optional: true

  before_validation :ensure_token, :ensure_expiry, on: :create

  validates :token, presence: true, uniqueness: true
  validates :leader_name, length: { maximum: 120 }

  scope :recent, -> { order(created_at: :desc) }
  scope :live, -> { where(claimed_at: nil, revoked_at: nil).where("expires_at > ?", Time.current) }

  def claimed? = claimed_at.present?
  def revoked? = revoked_at.present?
  def expired? = !claimed? && expires_at <= Time.current
  def usable? = !claimed? && !revoked? && !expired?
  def opened? = opened_at.present?

  # prepared → opened → claimed (or revoked / expired).
  def state
    return :claimed if claimed?
    return :revoked if revoked?
    return :expired if expired?

    opened? ? :opened : :prepared
  end

  def state_label
    { claimed: "Claimed ✓", revoked: "Link revoked", expired: "Link expired", opened: "Opened, not claimed yet",
      prepared: "Ready, not opened yet" }.fetch(state)
  end

  def leader_first_name = leader_name.to_s.split.first.presence

  def url(host: default_host) = Rails.application.routes.url_helpers.page_claim_url(token: token, host: host, protocol: "https")

  def mark_opened!
    update_column(:opened_at, Time.current) if opened_at.nil?
  end

  def revoke! = update!(revoked_at: Time.current)

  # The leader takes the page: they become its owner, the page goes public,
  # the drafts become theirs to publish, and whoever prepared it stays as an
  # admin helper (if keep_helper) or steps off. Safe against double claims.
  def claim!(user)
    raise NotClaimable, "Sign in to claim this page." unless user
    raise NotClaimable, "You prepared this page. Send the link to its leader to claim it." if user.id == prepared_by_id

    transaction do
      lock!
      raise NotClaimable, problem unless usable?

      hand_over_to!(user)
      update!(claimed_at: Time.current, claimed_by: user)
      page.claims.live.where.not(id: id).update_all(revoked_at: Time.current) # one owner, one link
    end
    notify_preparer
    PageWelcomeJob.perform_later(page) # the public welcome, an alert and a note from the founder
    true
  end

  # Why this link can't be used, in words for the person holding it.
  def problem
    case state
    when :claimed then "This page has already been claimed."
    when :revoked then "This link has been switched off. Ask Brethreign for a new one."
    when :expired then "This link has expired. Ask Brethreign for a new one."
    end
  end

  def share_text(host: default_host)
    hello = leader_first_name ? "Hi #{leader_first_name}" : "Hello"
    <<~TEXT.strip
      #{hello} 🙏 I've set up a page for #{page.name} on Brethreign so it's ready for you: your name, logo, links and a first post waiting.

      Tap to claim it (it takes a minute), then change anything you like:
      👉 #{url(host: host)}

      Once it's yours, your posts go out under #{page.name}'s name and people in many countries can follow along.
    TEXT
  end

  private

  def hand_over_to!(user)
    page.update!(status: :active) if page.prepared?
    mine = page.memberships.find_by(user_id: user.id)
    if mine
      mine.update!(role: :owner, status: :active, accepted_at: mine.accepted_at || Time.current)
    else
      page.memberships.create!(user: user, role: :owner, status: :active, accepted_at: Time.current)
    end
    page.memberships.where(role: :owner).where.not(user_id: user.id).find_each do |helper|
      keep_helper? ? helper.update!(role: :admin) : helper.destroy!
    end
    page.posts.where(status: :draft).update_all(user_id: user.id) # the drafts are theirs now
  end

  def notify_preparer
    Notification.create(user: prepared_by, actor: claimed_by, notifiable: page, notification_type: :page_claimed)
  rescue StandardError => e
    Rails.logger.warn("[PageClaim] couldn't notify: #{e.class}: #{e.message}")
  end

  def ensure_token = self.token ||= SecureRandom.urlsafe_base64(24)
  def ensure_expiry = self.expires_at ||= LIFETIME.from_now

  def default_host = Rails.application.config.action_mailer.default_url_options&.dig(:host) || "brethreign.com"
end
