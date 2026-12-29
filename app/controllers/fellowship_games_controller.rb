# frozen_string_literal: true

# Fellowship: pick who to read with and a passage set, then the game page,
# whose steps all answer JSON with the state from this player's side. See
# FellowshipGame.
class FellowshipGamesController < ApplicationController
  # A shared card's link (/fellowship?ref=ada) remembers who sent it before
  # sign-in, so a friend who joins is credited to them (ShareReferral).
  prepend_before_action :remember_sharer, only: :new
  before_action :authenticate_user!
  before_action :set_game, except: %i[new create]
  member_rate_limit to: 20, within: 1.hour, only: :create, name: "fellowship-invite",
                    message: "That's a lot of invites in an hour. Give it a little while."
  member_rate_limit to: 300, within: 10.minutes, only: %i[amen listen read answer react next_passage prayer prayed],
                    name: "fellowship-step", json: true

  PARTNERS = 5

  # GET /fellowship: the start screen.
  def new
    @partners = partners
    @themes = Fellowship::Passages.today
    @more_themes = Fellowship::Passages.themes - @themes
    @with = params[:with].presence
    @waiting = FellowshipGame.waiting.where.not(host_id: [ current_user.id, *current_user.blocked_user_ids ])
                             .includes(:host).order(created_at: :desc).limit(3)
  end

  # POST /fellowship: an invite by name (with=<user id>) or to anyone.
  def create
    theme = params[:theme].to_s
    theme = Fellowship::Passages::SURPRISE unless Fellowship::Passages.valid_theme?(theme)
    invitee = params[:with].to_s == "anyone" || params[:with].blank? ? nil : partner(params[:with])
    if params[:with].present? && params[:with].to_s != "anyone" && invitee.nil?
      return redirect_to(fellowship_path, alert: "You can invite your connections by name, or anyone online.")
    end

    # One open invite at a time: a second tap goes back to the one waiting.
    waiting = FellowshipGame.open.where(host_id: current_user.id, invitee_id: invitee&.id)
                            .where("expires_at > ?", Time.current).first
    return redirect_to(fellowship_game_path(waiting)) if waiting

    game = FellowshipGame.create!(host: current_user, invitee: invitee, theme: theme)
    if invitee
      Notification.create(user: invitee, actor: current_user, notifiable: game, notification_type: :fellowship_invite)
      FellowshipBroadcast.invite(game)
    else
      buzz = !FellowshipGame.where.not(id: game.id).recent_ping_by?(current_user)
      FellowshipBroadcast.ping(game)
      FellowshipInviteJob.perform_later(game) if buzz
    end
    FellowshipAudioJob.perform_later(game)
    redirect_to fellowship_game_path(game)
  end

  # GET /fellowship/:id(.json): the JSON is how a phone catches up after
  # the app was in the background, and how each page checks in.
  def show
    @game.seen_by!(current_user)
    respond_to do |format|
      format.html
      format.json { render json: @game.state_for(current_user) }
    end
  end

  # POST /fellowship/:id/join
  def join
    refusal = @game.join!(current_user)
    flash[:alert] = refusal if refusal
    redirect_to fellowship_game_path(@game)
  end

  # POST /fellowship/:id/cancel
  def cancel
    @game.cancel!(current_user)
    redirect_to fellowship_path, notice: "Invite cancelled."
  end

  def amen = respond_step(@game.amen!(current_user))
  def listen = respond_step(@game.listen!(current_user))
  def read = respond_step(@game.read!(current_user))
  def answer = respond_step(@game.answer!(current_user, params[:text]))
  def react = respond_step(@game.react!(current_user, params[:reaction]))
  def next_passage = respond_step(@game.next!(current_user))
  def leave = respond_step(@game.leave!(current_user))
  def prayer = respond_step(@game.prayer!(current_user, params[:text]))
  def prayed = respond_step(@game.prayed!(current_user))

  # POST /fellowship/:id/again: the same two, three new passages.
  def again
    fresh = @game.again!(current_user)
    redirect_to fellowship_game_path(fresh || @game)
  end

  private

  def remember_sharer
    return if user_signed_in? || params[:ref].blank?

    ShareReferral.capture(cookies: cookies, post: nil, ref: params[:ref], ip: request.remote_ip)
  end

  def set_game
    @game = FellowshipGame.find(params[:id])
    allowed = @game.player?(current_user) || @game.invitee_id == current_user.id || @game.open?
    raise ActiveRecord::RecordNotFound unless allowed
  end

  def respond_step(ok)
    render json: { ok: ok, state: @game.reload.state_for(current_user) }
  end

  # Connections, the ones you've had fellowship with and the most recently
  # around first.
  def partners
    blocked = current_user.blocked_user_ids
    people = current_user.connections.reject { |u| blocked.include?(u.id) || !u.active? }
    recent = FellowshipGame.recent_partner_ids(current_user)
    people.sort_by { |u| [ recent.index(u.id) || recent.size, -(u.last_seen_at&.to_i || 0) ] }.first(PARTNERS)
  end

  def partner(id)
    current_user.connections.find { |u| u.id == id.to_i && u.active? && !current_user.blocked_user_ids.include?(u.id) }
  end
end
