# frozen_string_literal: true

# Shared by every controller that works inside one community: finds it,
# makes sure the person is a member, and answers "what may they do here?".
#
#   leader  owner or admin: channels, members, invites
#   staff   leader or moderator: pins, removes posts, announcement channels
module CommunityScope
  extend ActiveSupport::Concern

  included do
    helper_method :community_membership, :community_leader?, :community_staff?
  end

  private

  def set_community_and_require_membership!
    @community = Community.find_by!(slug: params[:community_slug] || params[:slug])
    @membership = @community.membership_of(current_user)
    redirect_to communities_path, alert: "That community is private. Ask a member for the invite link." unless @membership
  end

  def community_membership = @membership
  def community_leader? = @membership&.leader? || false
  def community_staff? = @membership&.staff? || false

  # Posts this person may see (private channels they are not in are left out).
  def visible_breaths = @community.visible_breaths(current_user)

  def require_leader!
    redirect_to community_path(@community), alert: "Only the owner or an admin can do that." unless community_leader?
  end

  def require_staff!
    redirect_to community_path(@community), alert: "Only the owner, an admin or a moderator can do that." unless community_staff?
  end

  # What a post needs to be drawn: the channels this person sees and the
  # lists behind the @ and # pickers.
  def load_stream_context
    @channels = @community.visible_channels(current_user).ordered.to_a
    @channel = @channels.find { |c| c.slug == params[:channel] }
    people = @channel&.private? ? @community.audience(channel: @channel, level: :mentions).or(User.where(id: @community.owner_id)) : @community.members
    @mention_people = people.where.not(id: current_user.id).order(:username).limit(500).includes(:profile)
                            .map { |m| { handle: m.username, name: m.display_name.presence || m.username } }
    @mention_people.unshift({ handle: "everyone", name: "Alert everyone here" }) if community_staff?
    @mention_channels = @channels.map { |c| { slug: c.slug, name: c.name } }
  end

  # Everything a post shows, loaded in one go.
  def with_post_parts(scope)
    scope.includes(:channel, :reactions, :saves, :acks, { poll: %i[options votes] }, { images_attachments: :blob }, { files_attachments: :blob },
                   { user: { profile: { avatar_attachment: :blob } } },
                   { replies: [ :reactions, { user: { profile: { avatar_attachment: :blob } } } ] })
  end
end
