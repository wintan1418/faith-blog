# frozen_string_literal: true

# Communities: private groups joined by invite link (brethreign.com/c/<code>).
# Someone new opens the link, sees the community, joins Brethreign, and lands
# inside it already a member (PendingCommunityInvite).
class CommunitiesController < ApplicationController
  before_action :authenticate_user!, except: :join_confirm
  before_action :set_community, only: [ :show, :destroy, :leave, :rotate_invite, :remove_member, :describe, :poster ]
  before_action :require_membership!, only: [ :show, :poster ]
  before_action :require_owner!, only: [ :destroy, :rotate_invite, :remove_member, :describe ]

  def index
    @communities = current_user.communities
                               .left_joins(:breaths)
                               .select("communities.*, MAX(community_breaths.created_at) AS last_breath_at")
                               .group("communities.id")
                               .order(Arel.sql("MAX(community_breaths.created_at) DESC NULLS LAST, communities.created_at DESC"))
    @new_community = Community.new(kind: :church)
  end

  def show
    tabs = %w[stream prayers members] + (@community.workspace? ? %w[week asks] : [])
    @tab = params[:tab].presence_in(tabs) || "stream"
    @channels = @community.channels.ordered.to_a
    @channel = @channels.find { |c| c.slug == params[:channel] }
    @breaths = @community.breaths.stream_order.limit(200)
                         .includes(:channel, :reactions, { images_attachments: :blob }, { user: { profile: { avatar_attachment: :blob } } },
                                   { replies: [ :reactions, { user: { profile: { avatar_attachment: :blob } } } ] })
    @breaths = @breaths.where(channel_id: @channel.id) if @channel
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
    @memberships = @community.community_memberships.includes(user: { profile: { avatar_attachment: :blob } }).order(role: :desc, created_at: :asc)
    @members = @memberships.map(&:user)
    # What the @ and # pickers in the editors offer.
    @mention_people = @members.reject { |m| m.id == current_user.id }.map { |m| { handle: m.username, name: m.display_name.presence || m.username } }
    @mention_channels = @channels.map { |c| { slug: c.slug, name: c.name } }
    @welcome = flash[:community_welcome].present?
    @joined_this_week = @community.community_memberships.where(created_at: 7.days.ago..).count
    @kit = @community.starter_kit
    @checklist = (@kit.checklist if @community.owned_by?(current_user) && !current_user.card_dismissed?(@kit.checklist_key))
    @checklist = nil if @checklist&.all?(&:done)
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
      @community.community_memberships.find_by(user: current_user)&.destroy
      redirect_to communities_path, notice: "You've left “#{@community.name}”."
    end
  end

  def remove_member
    membership = @community.community_memberships.find_by!(user_id: params[:user_id])
    return redirect_to(community_path(@community, tab: "members"), alert: "You can't remove the owner.") if membership.owner?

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

  def require_membership!
    return if @community.member?(current_user)

    redirect_to communities_path, alert: "That community is private. Ask a member for the invite link."
  end

  def require_owner!
    return if @community.owned_by?(current_user)

    redirect_to community_path(@community), alert: "Only the community owner can do that."
  end

  def community_params
    params.expect(community: [ :name, :description, :kind ])
  end
end
