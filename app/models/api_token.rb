# frozen_string_literal: true

# A personal API token: lets a member post to Brethreign from another tool
# (a GoHighLevel workflow, Zapier, Make, a script). The token is shown once,
# when it's made; only its SHA-256 digest is kept. A token may be tied to one
# of the member's pages, so its posts go out as that page.
class ApiToken < ApplicationRecord
  PREFIX = "brk_"
  MAX_PER_USER = 10
  # What a token may do, picked when it's made (Settings > API).
  ACCESS = {
    "manage" => "posts:write posts:read", # post, list, edit and delete its posts
    "read" => "posts:read"                # list and read its posts only
  }.freeze

  belongs_to :user
  belongs_to :page, optional: true

  validates :name, presence: true, length: { maximum: 60 }
  validates :token_digest, presence: true, uniqueness: true
  validate :page_is_postable, if: -> { page_id.present? && (new_record? || will_save_change_to_page_id?) }
  validate :not_too_many, on: :create

  scope :active, -> { where(revoked_at: nil) }
  scope :newest_first, -> { order(created_at: :desc) }

  # The plain token, only on the record that made it (never stored).
  attr_reader :plain_token

  def self.digest(token) = OpenSSL::Digest::SHA256.hexdigest(token.to_s)

  # Makes a token for `user`; the returned record carries #plain_token once.
  def self.issue!(user:, name:, page: nil, access: "manage")
    token = "#{PREFIX}#{SecureRandom.base58(40)}"
    scopes = ACCESS.fetch(access.to_s, ACCESS["manage"])
    create!(user: user, name: name, page: page, scopes: scopes, token_digest: digest(token), token_hint: token.last(4)).tap do |record|
      record.instance_variable_set(:@plain_token, token)
    end
  end

  # The live token for a presented string, or nil (unknown, revoked, malformed,
  # or its owner is no longer an active member).
  def self.authenticate(token)
    token = token.to_s.strip
    return nil unless token.start_with?(PREFIX) && token.length.between?(20, 100)

    record = active.includes(:user).find_by(token_digest: digest(token))
    record if record&.user&.active?
  end

  def revoke! = update!(revoked_at: Time.current)
  def revoked? = revoked_at.present?

  def can?(scope) = scopes.to_s.split.include?(scope)
  def read_only? = !can?("posts:write")

  # Recorded at most once a minute, so a busy token doesn't write on every call.
  def touch_used!
    update_column(:last_used_at, Time.current) if last_used_at.nil? || last_used_at < 1.minute.ago
  end

  private

  def page_is_postable
    errors.add(:page, "must be a page you help run") unless user&.postable_pages&.any? { |p| p.id == page_id }
  end

  def not_too_many
    return unless user && user.api_tokens.active.count >= MAX_PER_USER

    errors.add(:base, "You can have up to #{MAX_PER_USER} tokens. Revoke one you no longer use first.")
  end
end
