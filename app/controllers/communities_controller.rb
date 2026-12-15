# frozen_string_literal: true

# Communities: private groups joined by invite link (brethreign.com/c/<code>).
# Someone new opens the link, sees the community, joins Brethreign, and lands
# inside it already a member (PendingCommunityInvite).
class CommunitiesController < ApplicationController
  include CommunityScope

  before_action :authenticate_user!, except: :join_confirm
  before_action :set_community, only: [ :destroy, :leave ]
  before_action :set_community_and_require_membership!, only: [ :show, :poster, :rotate_invite, :remove_member, :describe, :alerts, :set_role ]
  before_action :require_owner!, only: :destroy
  before_action :require_leader!, only: [ :rotate_invite, :remove_member, :describe, :set_role ]

  def index
    @communities = current_user.communities
                               .left_joins(:breaths)
                               .select("communities.*, MAX(community_breaths.created_at) AS last_breath_at")
                               .group("communities.id")
                               .order(Arel.sql("MAX(community_breaths.created_at) DESC NULLS LAST, communities.created_at DESC"))
    @new_community = Community.new(kind: :church)
    @unread = current_user.community_memberships.where.not(last_read_at: nil).includes(:community)
                          .to_h { |membership| [ membership.community_id, membership.unread_total ] }
  end

  # The community as a workspace: channels down the side, one channel's
  # messages (oldest first, newest at the bottom, by the message box) in the
  # middle. With no channel chosen it opens General.
  def show
    tabs = %w[stream prayers events members about] + (@community.workspace? ? %w[week asks] : [])
    @welcome = flash[:community_welcome].present?
    @tab = params[:tab].presence_in(tabs) || (@welcome ? "about" : "stream")
    load_stream_context
    @query = params[:q].to_s.strip.first(80).presence
    @saved_only = params[:saved].present?
    load_unread
    load_messages if @tab == "stream"
    if @community.workspace?
      @week = CommunityCheckin.this_week
      @checkins = @community.checkins.where(week_on: @week).includes(:user).order(:created_at).to_a
      @my_checkin = @checkins.find { |c| c.user_id == current_user.id }
      @last_week = @community.checkins.where(week_on: @week - 7).includes(:user).to_a
      @open_asks = @community.asks.open_ones.includes(:user).to_a
      @closed_asks = @community.asks.closed_ones.includes(:user).limit(10).to_a
    end
    @open_prayers = @community.prayers.prayer_open.recent.includes(:user)
    @answered_prayers = @community.prayers.prayer_answered.order(answered_at: :desc).limit(10).includes(:user)
    @upcoming_events = @community.events.upcoming.includes(:user, rsvps: :user).limit(50).to_a
    @past_events = (@tab == "events" ? @community.events.past.includes(:user, rsvps: :user).limit(10).to_a : [])
    @memberships = @community.community_memberships.includes(user: { profile: { avatar_attachment: :blob } }).by_rank
    @members = @memberships.map(&:user)
    @joined_this_week = @community.community_memberships.where(created_at: 7.days.ago..).count
    @kit = @community.starter_kit
    @checklist = (@kit.checklist if @community.owned_by?(current_user) && !current_user.card_dismissed?(@kit.checklist_key))
    @checklist = nil if @checklist&.all?(&:done)
  end

  # A member chooses how much this community alerts them.
  def alerts
    level = nested_param(:community_membership, :notify).to_s.presence_in(CommunityMembership.notifies.keys)
    @membership.update!(notify: level) if level
    redirect_to community_path(@community, tab: "members"), notice: "Alerts set to “#{CommunityMembership::NOTIFY_LABELS.dig(@membership.notify, 0)}”."
  end

  # The owner names admins and moderators; an admin names moderators.
  def set_role
    membership = @community.community_memberships.find_by!(user_id: params[:user_id])
    role = params[:role].to_s.presence_in(%w[admin moderator member])
    allowed = role && !membership.owner? && membership.user_id != current_user.id &&
              (@membership.owner? || (role != "admin" && !membership.admin?))
    return redirect_to(community_path(@community, tab: "members"), alert: "You can't change that person's role.") unless allowed

    membership.update!(role: role)
    redirect_to community_path(@community, tab: "members"), notice: "#{membership.user.username} is now #{membership.role_label.downcase == 'admin' ? 'an' : 'a'} #{membership.role_label.downcase}."
  end

  # Owner: set or change the one-line description (first-week checklist).
  def describe
    if @community.update(description: nested_param(:community, :description).to_s.strip.first(500))
      redirect_to community_path(@community), notice: "Description saved."
    else
      redirect_to community_path(@community), alert: @community.errors.full_messages.to_sentence
    end
  end

  # A printable A4 poster with the invite QR code, for a notice board,
  # an office kitchen or a meeting room.
  def poster
    @invite_url = community_invite_url(code: @community.invite_code)
    @qr_svg = RQRCode::QRCode.new(@invite_url, level: :m).as_svg(color: "07120d", shape_rendering: "crispEdges", module_size: 10,
                                                                 standalone: true, use_path: true, viewbox: true)
    render layout: false
  end

  def create
    @community = Community.new(community_params.merge(owner: current_user))
    if @community.save
      @community.community_memberships.create!(user: current_user, role: :owner)
      @community.create_starter_channels!
      @community.starter_kit.create_welcome_post!
      credit_outreach_invite(@community)
      redirect_to community_path(@community), notice: "“#{@community.name}” is ready. Share the invite link to bring your people in."
    else
      redirect_to communities_path, alert: @community.errors.full_messages.to_sentence
    end
  end

  # The invite link. People new to Brethreign see the community and are asked
  # to join (the invite waits for them); members go straight in; signed-in
  # people coming back from sign-up or sign-in join at once; others confirm.
  def join_confirm
    @community = Community.find_by(invite_code: params[:code])
    if @community.nil?
      return redirect_to((user_signed_in? ? communities_path : root_path), alert: "That invite link is no longer valid.")
    end

    unless user_signed_in?
      remember_community_invite(@community)
      @owner = @community.owner
      @faces = @community.members.includes(profile: { avatar_attachment: :blob }).limit(6)
      return render :invite_landing
    end
    return redirect_to(community_path(@community)) if @community.member?(current_user)

    if pending_community_code == @community.invite_code # back from sign-up / sign-in
      join_community!(@community)
      return welcome_into(@community)
    end
    @code = params[:code]
  end

  def join
    community = Community.find_by(invite_code: params[:code])
    if community.nil?
      redirect_to communities_path, alert: "That invite link is no longer valid."
    elsif community.member?(current_user)
      redirect_to community_path(community)
    else
      join_community!(community)
      welcome_into(community)
    end
  end

  def leave
    if @community.owned_by?(current_user)
      redirect_to community_path(@community), alert: "Owners can't leave their community. Delete it instead."
    else
      CommunityChannelMember.where(user_id: current_user.id, community_channel_id: @community.channels.select(:id)).destroy_all
      @community.community_memberships.find_by(user: current_user)&.destroy
      redirect_to communities_path, notice: "You've left “#{@community.name}”."
    end
  end

  def remove_member
    membership = @community.community_memberships.find_by!(user_id: params[:user_id])
    return redirect_to(community_path(@community, tab: "members"), alert: "You can't remove the owner.") if membership.owner?
    if membership.admin? && !@membership.owner?
      return redirect_to(community_path(@community, tab: "members"), alert: "Only the owner can remove an admin.")
    end

    CommunityChannelMember.where(user_id: membership.user_id, community_channel_id: @community.channels.select(:id)).destroy_all
    membership.destroy
    redirect_to community_path(@community, tab: "members"), notice: "Removed from “#{@community.name}”."
  end

  def destroy
    @community.destroy
    redirect_to communities_path, notice: "“#{@community.name}” has been deleted."
  end

  def rotate_invite
    @community.rotate_invite_code!
    redirect_to community_path(@community), notice: "New invite link ready. The old one no longer works."
  end

  private

  # Created after following an outreach email's start link: credit the invite.
  def credit_outreach_invite(community)
    token = session.delete(OutreachStartsController::SESSION_KEY)
    return if token.blank?

    invite = OutreachInvite.find_by(token: token)
    return unless invite

    # The first community made from the link is the one shown; reusable links
    # (the founder's own) keep counting every community started from them.
    invite.update_columns(community_id: invite.community_id || community.id, updated_at: Time.current)
    OutreachInvite.update_counters(invite.id, communities_count: 1)
  end

  def set_community
    @community = Community.find_by!(slug: params[:slug])
  end

  # What is unread, worked out before this visit marks it read. Looking at
  # a channel (not a search, not a link the browser is only preloading)
  # reads that channel.
  def load_unread
    @unread = @membership.unread_counts
    @read_before = @membership.read_before(@channel)
    preloading = request.headers["Sec-Purpose"].to_s.include?("prefetch") || request.headers["X-Sec-Purpose"].to_s.include?("prefetch")
    @membership.mark_read!(@channel) if @tab == "stream" && !@query && !@saved_only && !preloading
  end

  # The latest 200 messages of the open channel, oldest first. A search or
  # the Saved view looks across every channel the person can see.
  def load_messages
    scope = visible_breaths
    if @query || @saved_only
      scope = scope.where(channel_id: @channel.id) if @channel
      scope = scope.matching(@query) if @query
      scope = scope.where(id: current_user.community_saves.select(:community_breath_id)) if @saved_only
    else
      scope = scope.where(channel_id: @channel&.id)
      @pinned = scope.where.not(pinned_at: nil).order(pinned_at: :desc).limit(5).includes(:user).to_a
    end
    @breaths = with_post_parts(scope.order(created_at: :desc).limit(200)).to_a.reverse
  end

  def require_owner!
    return if @community.owned_by?(current_user)

    redirect_to community_path(@community), alert: "Only the community owner can do that."
  end

  def community_params
    params.expect(community: [ :name, :description, :kind ])
  end
end
