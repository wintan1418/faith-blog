# frozen_string_literal: true

# Communities: private groups joined by invite link (brethreign.com/c/<code>).
# Someone new opens the link, sees the community, joins Brethreign, and lands
# inside it already a member (PendingCommunityInvite).
class CommunitiesController < ApplicationController
  include CommunityScope

  # Messages drawn when a channel opens; older ones load as you scroll up.
  PAGE = 40
  MAX_JUMP = 3_000 # the most one jump to an old message will fetch

  before_action :authenticate_user!, except: :join_confirm
  before_action :set_community, only: [ :destroy, :leave ]
  before_action :set_community_and_require_membership!, only: [ :show, :older, :poster, :rotate_invite, :remove_member, :describe, :alerts, :set_role, :intro, :read_all,
                                                                :settings, :import_chat, :create_group, :join_group, :accept_request, :decline_request ]
  before_action :require_owner!, only: :destroy
  before_action :require_leader!, only: [ :rotate_invite, :remove_member, :describe, :set_role, :settings, :import_chat, :create_group, :accept_request, :decline_request ]

  def index
    @communities = current_user.communities.includes(:parent)
                               .left_joins(:breaths)
                               .select("communities.*, MAX(community_breaths.created_at) AS last_breath_at")
                               .group("communities.id")
                               .order(Arel.sql("MAX(community_breaths.created_at) DESC NULLS LAST, communities.created_at DESC"))
    @new_community = Community.new(kind: :church)
    @unread = current_user.community_memberships.where.not(last_read_at: nil).includes(:community)
                          .to_h { |membership| [ membership.community_id, membership.unread_total ] }
    load_card_previews(@communities.map(&:id))
  end

  # The community as a workspace: channels down the side, one channel's
  # messages (oldest first, newest at the bottom, by the message box) in the
  # middle. With no channel chosen it opens General.
  def show
    tabs = %w[stream home catchup prayers events members groups about] + (@community.workspace? ? %w[week asks] : []) + (@membership.leader? ? %w[pulse] : [])
    @welcome = flash[:community_welcome].present?
    @tab = params[:tab].presence_in(tabs) || (@welcome ? "about" : "stream")
    load_stream_context
    @query = params[:q].to_s.strip.first(80).presence
    @saved_only = params[:saved].present?
    load_unread
    load_messages if @tab == "stream"
    # Must-reads this person has not marked Seen, from every channel they can see.
    @must_reads = visible_breaths.must_read.where.not(user_id: current_user.id)
                                 .where.not(id: CommunityAck.where(user_id: current_user.id).select(:community_breath_id))
                                 .order(must_read_at: :desc).limit(5).includes(:user, :channel).to_a
    @groups = @community.groups.order(:name).to_a
    @my_group_ids = current_user.community_memberships.where(community_id: @groups.map(&:id)).pluck(:community_id).to_set
    @pulse = Community::Pulse.new(@community) if @tab == "pulse"
    @join_requests = (@membership.leader? ? @community.join_requests.includes(user: { profile: { avatar_attachment: :blob } }).order(:created_at).to_a : [])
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
    @upcoming_events = @community.events.upcoming.includes(:user, :slots, rsvps: :user).limit(50).to_a
    @past_events = (@tab == "events" ? @community.events.past.includes(:user, :slots, rsvps: :user).limit(10).to_a : [])
    @memberships = @community.community_memberships.includes(user: { profile: { avatar_attachment: :blob } }).by_rank
    @members = @memberships.map(&:user)
    @joined_this_week = @community.community_memberships.where(created_at: 7.days.ago..).count
    @kit = @community.starter_kit
    @checklist = (@kit.checklist if @community.owned_by?(current_user) && !current_user.card_dismissed?(@kit.checklist_key))
    @checklist = nil if @checklist&.all?(&:done)
  end

  # The next page of older messages in a channel, for scrolling up: only the
  # messages (and the loader for the page before them), no layout. With
  # `until` (a message further back, from a link), everything down to that
  # message comes in one go, plus a page before it.
  def older
    load_stream_context
    @read_before = @membership.read_before(@channel)
    anchor = visible_breaths.find_by(id: params[:before])
    return head(:not_found) unless anchor

    scope = visible_breaths.where(channel_id: @channel&.id)
                           .where("(community_breaths.created_at, community_breaths.id) < (?, ?)", anchor.created_at, anchor.id)
    size = PAGE
    if (target = visible_breaths.where(channel_id: @channel&.id).find_by(id: params[:until]))
      size += scope.where("(community_breaths.created_at, community_breaths.id) >= (?, ?)", target.created_at, target.id).count
    end
    breaths, more = message_page(scope, size.clamp(PAGE, MAX_JUMP))
    render partial: "communities/messages", locals: { breaths: breaths, more: more }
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

  # A new member says hello: into #introductions when there is one, else General.
  def intro
    channel = @community.visible_channels(current_user).find { |c| c.name.casecmp?("introductions") && c.can_post?(@membership) }
    breath = @community.breaths.build(user: current_user, channel: channel, body: params[:body].to_s.strip)
    if breath.save
      @membership.update_columns(introduced_at: Time.current)
      redirect_to community_path(@community, channel: channel&.slug, anchor: "cw-post-#{breath.id}"), notice: "You've said hello."
    else
      redirect_to community_path(@community), alert: breath.errors.full_messages.to_sentence
    end
  end

  # "Mark everything read" from the catch-up.
  def read_all
    now = Time.current.iso8601(3)
    reads = ([ nil ] + @community.visible_channels(current_user).to_a).to_h { |channel| [ @membership.read_key(channel), now ] }
    @membership.update_columns(last_read_at: @membership.last_read_at || Time.current, last_seen_at: Time.current, channel_reads: @membership.channel_reads.merge(reads))
    redirect_to community_path(@community), notice: "All caught up."
  end

  # Leaders: the community's colour, its public page and when it meets.
  def settings
    attrs = %i[accent public_page meeting_times location].index_with { |key| nested_param(:community, key) }.compact
    attrs = attrs.transform_values { |value| value.to_s.strip }
    if @community.update(attrs)
      redirect_to community_path(@community, tab: "about"), notice: "Saved."
    else
      redirect_to community_path(@community, tab: "about"), alert: @community.errors.full_messages.to_sentence
    end
  end

  # Leaders: bring a group's history across: a WhatsApp chat's .txt export,
  # or the .zip of a Slack workspace export.
  def import_chat
    if Community::SlackImport.slack_export?(params[:file])
      import_slack
    else
      result = Community::WhatsappImport.new(@community, by: current_user).call(params[:file])
      return redirect_to(community_path(@community, tab: "about"), alert: result.error) if result.error

      redirect_to community_path(@community, channel: result.channel.slug),
                  notice: "Brought across #{helpers.pluralize(result.count, 'message')} from #{helpers.pluralize(result.people, 'person')}."
    end
  end

  # Leaders: start a group inside this community (a cell group, a team).
  def create_group
    return redirect_to(community_path(@community, tab: "groups"), alert: "A group can't have groups of its own.") if @community.group?
    return redirect_to(community_path(@community, tab: "groups"), alert: "That is the most groups one community can have.") if @community.groups.count >= Community::GROUP_LIMIT

    leader = @community.members.find_by(id: params[:leader_id]) || current_user
    group = Community.new(name: params[:name].to_s.strip, description: params[:description].to_s.strip.presence, kind: :group,
                          owner: leader, parent: @community, accent: @community.accent)
    if group.save
      group.community_memberships.create!(user: leader, role: :owner)
      group.community_memberships.create!(user: current_user, role: :admin) unless leader == current_user
      group.starter_kit.create_welcome_post!
      redirect_to community_path(@community, tab: "groups"), notice: "“#{group.name}” is ready. Members of #{@community.name} can join it from here."
    else
      redirect_to community_path(@community, tab: "groups"), alert: group.errors.full_messages.to_sentence
    end
  end

  # Any member of the community walks into one of its groups.
  def join_group
    group = @community.groups.find_by!(slug: params[:group_slug])
    join_community!(group)
    redirect_to community_path(group), notice: "You're in “#{group.name}”."
  end

  # Leaders answer someone who asked to join from the public page.
  def accept_request
    request = @community.join_requests.find(params[:request_id])
    membership = @community.community_memberships.find_or_create_once_by!(user: request.user)
    Notification.create(user: request.user, actor: current_user, notifiable: @community, notification_type: :community_join_accepted) if membership.previously_new_record?
    request.destroy
    redirect_to community_path(@community, tab: "members"), notice: "#{request.user.username} is in."
  end

  def decline_request
    @community.join_requests.find(params[:request_id]).destroy
    redirect_to community_path(@community, tab: "members"), notice: "Request declined."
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

  def import_slack
    result = Community::SlackImport.new(@community, by: current_user).call(params[:file])
    return redirect_to(community_path(@community, tab: "about"), alert: result.error) if result.error

    redirect_to community_path(@community, channel: result.channel&.slug),
                notice: "Brought across #{helpers.pluralize(result.count, 'message')} and #{helpers.pluralize(result.replies, 'thread reply', plural: 'thread replies')} " \
                        "from #{helpers.pluralize(result.people, 'person')} into #{helpers.pluralize(result.channels, 'channel')}."
  end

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
    @catch_up = Community::CatchUp.new(@membership, unread: @unread)
    @catch_up.items if @tab.in?(%w[catchup home]) || @catch_up.worth_it? # worked out before this visit reads anything
    preloading = request.headers["Sec-Purpose"].to_s.include?("prefetch") || request.headers["X-Sec-Purpose"].to_s.include?("prefetch")
    @membership.mark_read!(@channel) if @tab == "stream" && !@query && !@saved_only && !preloading
  end

  # The latest PAGE messages of the open channel, oldest first (older ones
  # load as you scroll up). A search or the Saved view looks across every
  # channel the person can see, up to 200 results.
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
    @breaths, @more = message_page(scope, @query || @saved_only ? 200 : PAGE)
  end

  # Up to `size` messages before a point, oldest first, and whether there are more.
  def message_page(scope, size)
    rows = with_post_parts(scope.reorder(created_at: :desc, id: :desc).limit(size + 1)).to_a
    [ rows.first(size).reverse, rows.size > size ]
  end

  def require_owner!
    return if @community.owned_by?(current_user)

    redirect_to community_path(@community), alert: "Only the community owner can do that."
  end

  def community_params
    params.expect(community: [ :name, :description, :kind ])
  end

  # Each card on the list shows a few members' faces and the latest message,
  # like a chat list. Only General and public channels are previewed, so a
  # private channel's words never show on the card.
  def load_card_previews(ids)
    open_breaths = CommunityBreath.where(community_id: ids)
                                  .left_joins(:channel)
                                  .where("community_breaths.channel_id IS NULL OR community_channels.private = ?", false)
    latest_ids = open_breaths.group(:community_id).maximum(:id).values
    @latest = CommunityBreath.where(id: latest_ids).includes(:user).index_by(&:community_id)
    member_ids = CommunityMembership.where(community_id: ids).order(created_at: :desc).pluck(:community_id, :user_id)
                                    .group_by(&:first).transform_values { |rows| rows.map(&:last).first(4) }
    people = User.where(id: member_ids.values.flatten.uniq).includes(profile: { avatar_attachment: :blob }).index_by(&:id)
    @faces = member_ids.transform_values { |uids| uids.filter_map { |uid| people[uid] } }
  end
end
