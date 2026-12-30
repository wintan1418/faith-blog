# frozen_string_literal: true

# Who brought this member in (their personal invite link, or an accepted
# email invitation) and everyone they brought in. See InviteAttribution.
module User::Invitations
  extend ActiveSupport::Concern

  included do
    has_many :sent_invitations, class_name: "Invitation", foreign_key: :inviter_id, dependent: :destroy
    has_many :accepted_invitations, class_name: "Invitation", foreign_key: :invited_user_id, dependent: :nullify
    belongs_to :invited_by, class_name: "User", optional: true
    has_many :invitees, class_name: "User", foreign_key: :invited_by_id, inverse_of: :invited_by, dependent: :nullify
  end

  # Has a personal invite page (/join/username) that sends people their way,
  # and may be credited for breaths they share (ShareReferral): an active adult
  # account that moderators haven't restricted, suspended or banned. Everyone
  # else's link shows the generic join page.
  def can_invite_by_link?
    active? && !site_monitor? && !profile&.minor? && !risk_profile&.at_least?(:restricted)
  end

  private

  # Anyone who invited this email sees "Accepted", however the person
  # signed up: Google, the app, or later without the invite link.
  def accept_pending_invitations
    pending = Invitation.pending.where(email: email.to_s.strip.downcase)
    first_inviter_id = pending.order(:created_at).pick(:inviter_id)
    pending.update_all(invited_user_id: id, accepted_at: Time.current, updated_at: Time.current)
    # The first person who emailed them an invite is who brought them in; a
    # personal invite link (InviteAttribution) never overrides that.
    return unless first_inviter_id && invited_by_id.nil? && first_inviter_id != id

    update_column(:invited_by_id, first_inviter_id)
    # Start them off following whoever invited them (see InviteAttribution).
    User.active.find_by(id: first_inviter_id)&.then { |inviter| follow(inviter) }
  end
end
